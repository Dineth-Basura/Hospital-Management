package com.hms.ai;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;
import org.springframework.util.StringUtils;

/**
 * AI assistant settings ({@code hms.ai.*}). The Gemini key comes from the HMS_GEMINI_API_KEY environment variable or
 * the untracked file backend/config/gemini.local.properties; it is never logged or sent to the app.
 */
@ConfigurationProperties(prefix = "hms.ai")
public record AiProperties(@DefaultValue("true") boolean enabled, String apiKey,
                           @DefaultValue("gemini-3.8-flash") String model,
                           @DefaultValue("https://generativelanguage.googleapis.com/v1beta") String baseUrl,
                           @DefaultValue("30") int timeoutSeconds, @DefaultValue("4") int maxToolCalls,
                           @DefaultValue("20") int maxRows, @DefaultValue("20") int staffPerTenMinutes,
                           @DefaultValue("200") int staffPerDay, @DefaultValue("10") int visitorPerTenMinutes,
                           @DefaultValue("500") int visitorsPerDay, @DefaultValue("Asia/Colombo") String timeZone,
                           @DefaultValue("") String hospitalInfo) {

    static final String PLACEHOLDER = "GEMINI_API_KEY_HERE";

    public AiProperties {
        apiKey = apiKey == null ? "" : apiKey.strip().replaceAll("^[\"']|[\"']$", "").strip();
    }

    /** False until a real key is set, and then everything that needs the assistant says so. */
    public boolean ready() {
        return enabled && StringUtils.hasText(apiKey) && !apiKey.equals(PLACEHOLDER);
    }

    /** Never prints the key. */
    @Override
    public String toString() {
        return "AiProperties[ready=" + ready() + ", model=" + model + "]";
    }
}
