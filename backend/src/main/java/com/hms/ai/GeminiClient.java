package com.hms.ai;

import tools.jackson.databind.JsonNode;

import java.util.Map;

/** One call to the language model. An interface so tests can use a scripted model instead of Google. */
public interface GeminiClient {

    /** Sends a generateContent request body and returns the response body. */
    JsonNode generate(Map<String, Object> request);
}
