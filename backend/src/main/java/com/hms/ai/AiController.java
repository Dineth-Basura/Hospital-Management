package com.hms.ai;

import com.hms.ai.AiDtos.AskRequest;
import com.hms.ai.AiDtos.AskResponse;
import com.hms.ai.AiDtos.AssistantStatus;
import com.hms.security.ClientIp;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequiredArgsConstructor
public class AiController {

    private final AiAssistantService service;

    @GetMapping("/api/public/assistant")
    public AssistantStatus visitorStatus() {
        return service.visitorStatus();
    }

    @PostMapping("/api/public/assistant")
    public AskResponse askVisitor(@Valid @RequestBody AskRequest req, HttpServletRequest http) {
        return new AskResponse(service.askVisitor(req, ClientIp.of(http)));
    }

    /** Staff only (SecurityConfig: every other /api path needs a staff role). */
    @GetMapping("/api/assistant")
    public AssistantStatus status() {
        return service.staffStatus();
    }

    @PostMapping("/api/assistant")
    public AskResponse ask(@Valid @RequestBody AskRequest req, HttpServletRequest http) {
        return new AskResponse(service.askStaff(req, ClientIp.of(http)));
    }
}
