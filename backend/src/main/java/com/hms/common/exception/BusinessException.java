package com.hms.common.exception;

/** Thrown when a request is valid in shape but violates a business rule (HTTP 409/400). */
public class BusinessException extends RuntimeException {
    public BusinessException(String message) {
        super(message);
    }
}
