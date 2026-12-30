package com.hms.department;

import com.hms.common.exception.BusinessException;
import com.hms.common.exception.ResourceNotFoundException;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Sort;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequiredArgsConstructor
public class DepartmentController {

    private final DepartmentRepository repository;

    public record DepartmentRequest(@NotBlank @Size(max = 100) String name,
                                    @NotBlank @Size(max = 20) String code,
                                    @Size(max = 500) String description,
                                    @Size(max = 60) String location,
                                    Boolean active) {
    }

    public record DepartmentResponse(Long id, String name, String code, String description, String location,
                                     boolean active) {
        static DepartmentResponse from(Department d) {
            return new DepartmentResponse(d.getId(), d.getName(), d.getCode(), d.getDescription(), d.getLocation(),
                    d.isActive());
        }
    }

    @GetMapping("/api/public/departments")
    @Transactional(readOnly = true)
    public List<DepartmentResponse> publicList() {
        return repository.findByActiveTrueOrderByName().stream().map(DepartmentResponse::from).toList();
    }

    @GetMapping("/api/departments")
    @Transactional(readOnly = true)
    public List<DepartmentResponse> list() {
        return repository.findAll(Sort.by("name")).stream().map(DepartmentResponse::from).toList();
    }

    @PostMapping("/api/departments")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasRole('ADMIN')")
    @Transactional
    public DepartmentResponse create(@Valid @RequestBody DepartmentRequest req) {
        if (repository.existsByNameIgnoreCase(req.name()) || repository.existsByCodeIgnoreCase(req.code())) {
            throw new BusinessException("A department with this name or code already exists");
        }
        Department d = new Department();
        apply(d, req);
        return DepartmentResponse.from(repository.save(d));
    }

    @PutMapping("/api/departments/{id}")
    @PreAuthorize("hasRole('ADMIN')")
    @Transactional
    public DepartmentResponse update(@PathVariable Long id, @Valid @RequestBody DepartmentRequest req) {
        Department d = repository.findById(id).orElseThrow(() -> new ResourceNotFoundException("Department", id));
        apply(d, req);
        return DepartmentResponse.from(d);
    }

    private void apply(Department d, DepartmentRequest req) {
        d.setName(req.name().trim());
        d.setCode(req.code().trim().toUpperCase());
        d.setDescription(req.description());
        d.setLocation(req.location());
        d.setActive(req.active() == null || req.active());
    }
}
