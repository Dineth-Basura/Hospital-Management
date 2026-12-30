package com.hms.ai;

import lombok.RequiredArgsConstructor;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.Map;

/** Calls Google's Gemini API directly. Only status codes are logged: never the key, the question or the answer. */
@Component
@RequiredArgsConstructor
public class HttpGeminiClient implements GeminiClient {

    private static final Logger log = LoggerFactory.getLogger(HttpGeminiClient.class);

    private final AiProperties props;
    private final ObjectMapper json = new ObjectMapper();
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(8)).build();

    @Override
    public JsonNode generate(Map<String, Object> request) {
        HttpResponse<String> res;
        try {
            HttpRequest req = HttpRequest.newBuilder(
                            URI.create(props.baseUrl() + "/models/" + props.model() + ":generateContent"))
                    .timeout(Duration.ofSeconds(props.timeoutSeconds()))
                    .header("Content-Type", "application/json")
                    .header("x-goog-api-key", props.apiKey())
                    .POST(HttpRequest.BodyPublishers.ofString(json.writeValueAsString(request)))
                    .build();
            res = http.send(req, HttpResponse.BodyHandlers.ofString());
        } catch (IllegalArgumentException e) {
            // A key or model name with spaces or line breaks. The message would repeat the value, so it is not logged.
            log.warn("The Gemini key or model name contains characters that are not allowed");
            throw notSetUp();
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw unavailable();
        } catch (IOException e) {
            log.warn("The AI service could not be reached: {}", e.getClass().getSimpleName());
            throw unavailable();
        }
        if (res.statusCode() == 200) {
            try {
                return json.readTree(res.body());
            } catch (RuntimeException e) {
                log.warn("The AI service sent an answer that could not be read");
                throw unavailable();
            }
        }
        log.warn("The AI service answered with HTTP {}", res.statusCode());
        throw switch (res.statusCode()) {
            case 429 -> new AiException(HttpStatus.TOO_MANY_REQUESTS,
                    "The assistant is busy. Please try again in a minute.");
            case 400, 401, 403, 404 -> notSetUp();
            default -> unavailable();
        };
    }

    private static AiException notSetUp() {
        return new AiException(HttpStatus.SERVICE_UNAVAILABLE,
                "The assistant is not set up correctly. An administrator must check the Gemini key and model.");
    }

    private static AiException unavailable() {
        return new AiException(HttpStatus.SERVICE_UNAVAILABLE,
                "The assistant is not available right now. Please try again.");
    }
}
