package com.hms.security;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;

import java.io.IOException;
import java.time.Instant;

final class JsonErrorWriter {
    private JsonErrorWriter() {
    }

    static void write(HttpServletResponse response, HttpServletRequest request, int status, String error,
                      String message) throws IOException {
        response.setStatus(status);
        response.setContentType("application/json");
        String path = request.getRequestURI().replace("\"", "");
        response.getWriter().write("{\"timestamp\":\"" + Instant.now() + "\",\"status\":" + status
                + ",\"error\":\"" + error + "\",\"message\":\"" + message + "\",\"path\":\"" + path + "\"}");
    }
}
