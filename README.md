# ColdFusion 2025 AI SEO Metadata Example

This repository contains two versions of a sample ColdFusion component, `seo_and_metadata_ai.cfc`, demonstrating how to use ColdFusion 2025’s native AI support to generate SEO titles and meta descriptions for CMS-style page content.

The sample is intentionally practical: it accepts page context, calls ColdFusion’s native `ChatModel().chat()` API, requests a strict JSON response, validates the model output, and returns a safe suggestion without saving or publishing anything automatically.

## Included files

### `seo_and_metadata_ai_commented.cfc`

A heavily commented version that explains the design decisions, AI flow, validation strategy, provider abstraction, prompt hygiene, error handling, and output guardrails. This version is best for learning, adapting, or walking through the implementation.

### `seo_and_metadata_ai.cfc`

A clean, uncommented version for developers who want the same implementation without the explanatory text. This version is easier to scan and drop into an existing project as a starting point.

## What it demonstrates

- Using ColdFusion 2025 native AI with `ChatModel().chat()`
- Keeping provider credentials server-side
- Generating SEO metadata from existing page content
- Requesting structured JSON from the model
- Validating AI output before returning it
- Failing gracefully when AI is unavailable
- Keeping the user in control of what gets saved
- Avoiding direct browser exposure of provider details, model settings, or API keys

These files are provided free to use, copy, modify, and adapt in your own ColdFusion applications. Review and adjust the provider configuration, model, limits, logging, validation, and security rules for your environment before using them in production.