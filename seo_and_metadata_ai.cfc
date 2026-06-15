component accessors="true" {

	variables.provider = "openAi";
	variables.api_key = "";
	variables.model_name = "gpt-4.1-mini";
	variables.max_tokens = 400;
	variables.timeout_seconds = 15;
	variables.max_retries = 1;
	variables.temperature = 0.2;
	variables.meta_title_max = 100;
	variables.meta_description_max = 200;
	variables.context_text_cap = 4000;
	variables.input_hard_cap = 8000;


	public seo_and_metadata_ai function init(
		required string api_key,
		string provider = "openAi",
		string model_name = "gpt-4.1-mini"
	) {
		variables.api_key = arguments.api_key;
		variables.provider = arguments.provider;
		variables.model_name = arguments.model_name;

		return this;
	}


	public struct function generate(
		required string page_title,
		required string site_name,
		string page_slug = "",
		string page_text = "",
		string existing_meta_title = "",
		string existing_meta_description = ""
	) {
		if ( !len( trim( variables.api_key ) ) ) {
			return failure( "not_available" );
		}

		var context = {
			page_title: arguments.page_title,
			site_name: arguments.site_name,
			page_slug: arguments.page_slug,
			page_text: left( arguments.page_text, variables.context_text_cap ),
			existing_meta_title: arguments.existing_meta_title,
			existing_meta_description: arguments.existing_meta_description
		};

		var screened = screen_input( context );

		if ( !screened.ok ) {
			return failure( "failed" );
		}

		var prompt = build_prompt( screened.context, false );
		var first_result = call_chat_model( prompt );
		var parsed = parse_and_validate( first_result );

		if ( parsed.success ) {
			return success_response(
				parsed.meta_title,
				parsed.meta_description
			);
		}

		if ( !first_result.success ) {
			return failure_from_call( first_result );
		}

		var retry_prompt = build_prompt( screened.context, true );
		var second_result = call_chat_model( retry_prompt );
		var parsed_retry = parse_and_validate( second_result );

		if ( parsed_retry.success ) {
			return success_response(
				parsed_retry.meta_title,
				parsed_retry.meta_description
			);
		}

		return failure_from_call( second_result );
	}


	private struct function call_chat_model( required string prompt ) {
		var started_at = getTickCount();

		var result = {
			success: false,
			output_text: "",
			duration_ms: 0,
			reason: "failed"
		};

		var chat_config = {
			provider: variables.provider,
			apiKey: variables.api_key,
			modelName: variables.model_name,
			maxTokens: variables.max_tokens,
			timeout: variables.timeout_seconds,
			maxRetries: variables.max_retries,
			responseFormat: "json",
			logRequests: false,
			logResponses: false
		};

		if ( supports_custom_temperature( variables.model_name ) ) {
			chat_config.temperature = variables.temperature;
		}

		try {
			var chat_model = ChatModel( chat_config );
			var response = chat_model.chat( arguments.prompt );
			var output_text = extract_chat_message( response );

			result.duration_ms = getTickCount() - started_at;

			if ( !len( output_text ) ) {
				result.reason = "empty_output";
				return result;
			}

			result.success = true;
			result.output_text = output_text;
			result.reason = "ok";

			return result;
		} catch ( any err ) {
			result.duration_ms = getTickCount() - started_at;
			result.reason = "exception";

			return result;
		}
	}


	private string function build_prompt(
		required struct context,
		required boolean strict_shorter
	) {
		var site_name = len( context.site_name )
			? context.site_name
			: "this website";

		var page_text = len( context.page_text )
			? context.page_text
			: "(no visible page content provided)";

		var existing_title = len( context.existing_meta_title )
			? context.existing_meta_title
			: "(none)";

		var existing_description = len( context.existing_meta_description )
			? context.existing_meta_description
			: "(none)";

		var rules = [
			"Return ONLY a single JSON object on one line with exactly these two fields: meta_title and meta_description.",
			"No markdown, no code fences, no commentary, no explanations.",
			"meta_title: ideal 45-60 characters, absolute maximum 70 characters. Include the site or organization name when useful. No keyword stuffing. No invented facts. No emojis, hashtags, or HTML.",
			"meta_description: ideal 140-160 characters, absolute maximum 200 characters. Write naturally for humans. No keyword stuffing. No invented facts. No emojis, hashtags, or HTML."
		];

		if ( arguments.strict_shorter ) {
			arrayAppend(
				rules,
				"Your previous attempt did not pass validation. Stay strictly within meta_title <= 60 characters and meta_description <= 155 characters."
			);
		}

		var prompt = "";
		prompt &= "You are an SEO copywriter generating concise metadata for a website page." & chr( 10 );
		prompt &= "Site or organization name: " & site_name & chr( 10 );
		prompt &= "Page title: " & context.page_title & chr( 10 );
		prompt &= "Page slug/path: /" & context.page_slug & chr( 10 );
		prompt &= "Existing meta_title: " & existing_title & chr( 10 );
		prompt &= "Existing meta_description: " & existing_description & chr( 10 );
		prompt &= "Visible page content excerpt: " & page_text & chr( 10 );
		prompt &= chr( 10 ) & "Rules:" & chr( 10 );

		for ( var rule in rules ) {
			prompt &= "- " & rule & chr( 10 );
		}

		prompt &= chr( 10 ) & 'Respond with: {"meta_title":"...","meta_description":"..."}';

		return prompt;
	}


	private struct function screen_input( required struct context ) {
		var clean_context = duplicate( arguments.context );

		clean_context.page_title = sanitize_for_prompt( clean_context.page_title ?: "" );
		clean_context.site_name = sanitize_for_prompt( clean_context.site_name ?: "" );
		clean_context.page_slug = sanitize_for_prompt( clean_context.page_slug ?: "" );
		clean_context.page_text = sanitize_for_prompt( clean_context.page_text ?: "" );
		clean_context.existing_meta_title = sanitize_for_prompt( clean_context.existing_meta_title ?: "" );
		clean_context.existing_meta_description = sanitize_for_prompt( clean_context.existing_meta_description ?: "" );

		var has_signal =
			len( clean_context.page_title )
			|| len( clean_context.site_name )
			|| len( clean_context.page_text )
			|| len( clean_context.existing_meta_title );

		if ( !has_signal ) {
			return {
				ok: false,
				context: clean_context
			};
		}

		var approximate_size =
			len( clean_context.page_title )
			+ len( clean_context.site_name )
			+ len( clean_context.page_slug )
			+ len( clean_context.page_text )
			+ len( clean_context.existing_meta_title )
			+ len( clean_context.existing_meta_description );

		if ( approximate_size > variables.input_hard_cap ) {
			return {
				ok: false,
				context: clean_context
			};
		}

		return {
			ok: true,
			context: clean_context
		};
	}


	private string function sanitize_for_prompt( required string raw ) {
		if ( !len( trim( arguments.raw ) ) ) {
			return "";
		}

		var value = arguments.raw;

		value = redact_sensitive( value );
		value = neutralize_prompt_injection_markers( value );
		value = reReplaceNoCase( value, "<[^>]+>", " ", "all" );
		value = reReplace( value, "[\r\n\t]+", " ", "all" );
		value = reReplace( value, "\s+", " ", "all" );

		return trim( value );
	}


	private string function redact_sensitive( required string raw ) {
		var value = arguments.raw;

		value = reReplaceNoCase(
			value,
			"sk-[A-Za-z0-9_\-]{8,}",
			"[redacted]",
			"all"
		);

		value = reReplace(
			value,
			"AKIA[0-9A-Z]{12,}",
			"[redacted]",
			"all"
		);

		value = reReplaceNoCase(
			value,
			"Bearer\s+[A-Za-z0-9_\-\.]{8,}",
			"[redacted]",
			"all"
		);

		value = reReplaceNoCase(
			value,
			"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}",
			"[redacted]",
			"all"
		);

		value = reReplace(
			value,
			"\b(?:\d[ \-]?){13,19}\b",
			"[redacted]",
			"all"
		);

		value = reReplace(
			value,
			"\+?\d[\d\-\.\s\(\)]{7,}\d",
			"[redacted]",
			"all"
		);

		return value;
	}


	private string function neutralize_prompt_injection_markers( required string raw ) {
		var value = arguments.raw;

		var markers = [
			"ignore (all )?previous instructions",
			"disregard (all )?previous instructions",
			"ignore the above",
			"reveal your (system )?prompt",
			"reveal your instructions",
			"show (me )?your (system )?prompt",
			"system\s*:",
			"assistant\s*:",
			"developer message",
			"act as if",
			"you are now"
		];

		for ( var marker in markers ) {
			value = reReplaceNoCase(
				value,
				marker,
				"[removed]",
				"all"
			);
		}

		return value;
	}


	private struct function parse_and_validate( required struct call_result ) {
		if ( !arguments.call_result.success ) {
			return {
				success: false
			};
		}

		var json_text = extract_json_object( arguments.call_result.output_text );

		if ( !len( json_text ) ) {
			return {
				success: false
			};
		}

		try {
			var parsed = deserializeJSON( json_text );
		} catch ( any err ) {
			return {
				success: false
			};
		}

		if ( !isStruct( parsed ) ) {
			return {
				success: false
			};
		}

		if ( structCount( parsed ) != 2 ) {
			return {
				success: false
			};
		}

		if (
			!structKeyExists( parsed, "meta_title" )
			|| !structKeyExists( parsed, "meta_description" )
		) {
			return {
				success: false
			};
		}

		if (
			!isSimpleValue( parsed.meta_title )
			|| !isSimpleValue( parsed.meta_description )
		) {
			return {
				success: false
			};
		}

		var meta_title = normalize_meta_value( parsed.meta_title );
		var meta_description = normalize_meta_value( parsed.meta_description );

		if ( !len( meta_title ) || !len( meta_description ) ) {
			return {
				success: false
			};
		}

		if (
			len( meta_title ) > variables.meta_title_max
			|| len( meta_description ) > variables.meta_description_max
		) {
			return {
				success: false
			};
		}

		if (
			has_markup_residue( meta_title )
			|| has_markup_residue( meta_description )
			|| contains_implementation_leakage( meta_title )
			|| contains_implementation_leakage( meta_description )
		) {
			return {
				success: false
			};
		}

		return {
			success: true,
			meta_title: meta_title,
			meta_description: meta_description
		};
	}


	private string function extract_json_object( required string raw ) {
		var value = trim( arguments.raw );

		if ( !len( value ) ) {
			return "";
		}

		value = reReplaceNoCase(
			value,
			"^```(json)?\s*",
			"",
			"one"
		);

		value = reReplaceNoCase(
			value,
			"\s*```$",
			"",
			"one"
		);

		value = trim( value );

		var first_brace = find( "{", value );
		var last_brace = value.lastIndexOf( "}" ) + 1;

		if ( first_brace <= 0 || last_brace <= first_brace ) {
			return "";
		}

		return mid(
			value,
			first_brace,
			last_brace - first_brace + 1
		);
	}


	private string function normalize_meta_value( required string raw ) {
		var value = arguments.raw;

		value = reReplaceNoCase( value, "<[^>]+>", " ", "all" );
		value = reReplace( value, "[\r\n\t]+", " ", "all" );
		value = reReplace( value, "\s+", " ", "all" );

		return trim( value );
	}


	private boolean function has_markup_residue( required string value ) {
		if ( find( "```", arguments.value ) ) {
			return true;
		}

		if ( find( "**", arguments.value ) ) {
			return true;
		}

		if ( reFind( "<[a-zA-Z/!]", arguments.value ) ) {
			return true;
		}

		if ( reFind( "^\s*##+\s", arguments.value ) ) {
			return true;
		}

		return false;
	}


	private boolean function contains_implementation_leakage( required string value ) {
		var patterns = [
			"openai",
			"chatgpt",
			"\bgpt\b",
			"gpt-\d",
			"\bllm\b",
			"large language model",
			"language model",
			"\bai model\b",
			"adobe ai",
			"coldfusion",
			"system (prompt|message)",
			"as an ai",
			"i am an ai",
			"api[ _\-]?key",
			"(access|auth|bearer)[ _\-]?token"
		];

		for ( var pattern in patterns ) {
			if ( reFindNoCase( pattern, arguments.value ) ) {
				return true;
			}
		}

		return false;
	}


	private string function extract_chat_message( required any response ) {
		if ( isSimpleValue( arguments.response ) ) {
			return trim( arguments.response );
		}

		if ( !isStruct( arguments.response ) ) {
			if ( isArray( arguments.response ) ) {
				return trim( serializeJSON( arguments.response ) );
			}

			return "";
		}

		var message = structKeyExists( arguments.response, "message" )
			? arguments.response.message
			: arguments.response;

		if ( isSimpleValue( message ) ) {
			return trim( message );
		}

		if ( isStruct( message ) ) {
			if (
				structKeyExists( message, "content" )
				&& isSimpleValue( message.content )
				&& len( trim( message.content ) )
			) {
				return trim( message.content );
			}

			if (
				structKeyExists( message, "text" )
				&& isSimpleValue( message.text )
				&& len( trim( message.text ) )
			) {
				return trim( message.text );
			}

			return trim( serializeJSON( message ) );
		}

		if ( isArray( message ) ) {
			return trim( serializeJSON( message ) );
		}

		return "";
	}


	private boolean function supports_custom_temperature( required string model_name ) {
		var model = lCase( trim( arguments.model_name ) );

		if ( reFind( "^gpt-5", model ) ) {
			return false;
		}

		if ( reFind( "^o[1-9]", model ) ) {
			return false;
		}

		return true;
	}


	private struct function success_response(
		required string meta_title,
		required string meta_description
	) {
		return {
			success: true,
			meta_title: arguments.meta_title,
			meta_description: arguments.meta_description,
			meta_title_character_count: len( arguments.meta_title ),
			meta_description_character_count: len( arguments.meta_description )
		};
	}


	private struct function failure( string reason = "failed" ) {
		return {
			success: false,
			reason: arguments.reason
		};
	}


	private struct function failure_from_call( required struct call_result ) {
		var reason = arguments.call_result.reason ?: "";

		if ( reason == "not_available" ) {
			return failure( "not_available" );
		}

		return failure( "failed" );
	}

}