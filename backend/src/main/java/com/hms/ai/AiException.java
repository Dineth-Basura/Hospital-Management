package com.hms.ai;

import org.springframework.http.HttpStatus;

/** The assistant cannot answer right now. The message is written for the person asking. */
public class AiException extends RuntimeException {

    private final HttpStatus status;

    public AiException(HttpStatus status, String message) {
        super(message);
        this.status = status;
    }

    public HttpStatus status() {
        return status;
    }
}
