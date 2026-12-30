package com.hms.google;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;
import org.springframework.util.StringUtils;

/**
 * "Sign in with Google" for patients ({@code hms.google.*}). The client ID is public (every browser sees it); the
 * client secret is not used. An empty client ID switches the feature off.
 */
@ConfigurationProperties(prefix = "hms.google")
public record GoogleProperties(@DefaultValue("") String clientId,
                               @DefaultValue("https://www.googleapis.com/oauth2/v3/certs") String keysUrl) {

    public GoogleProperties {
        clientId = clientId.strip();
    }

    public boolean enabled() {
        return StringUtils.hasText(clientId);
    }
}
