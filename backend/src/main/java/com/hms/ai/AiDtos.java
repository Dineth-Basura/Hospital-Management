package com.hms.ai;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

import java.util.List;

public final class AiDtos {
    private AiDtos() {
    }

    /** One earlier turn of the chat. The server keeps no chat history; the app sends the last few turns. */
    public record Turn(@NotNull @Pattern(regexp = "user|assistant") String role,
                       @NotBlank @Size(max = 4000) String text) {
    }

    /** {@code patientId} is the patient page the user has open, so "this patient" can be understood. */
    public record AskRequest(@NotBlank @Size(max = 1000) String question, @Size(max = 10) List<@Valid Turn> history,
                             Long patientId) {
    }

    public record AskResponse(String answer) {
    }

    public record AssistantStatus(boolean available, List<String> examples, String message) {
    }
}
