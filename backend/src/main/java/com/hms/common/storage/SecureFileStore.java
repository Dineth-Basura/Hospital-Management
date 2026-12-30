package com.hms.common.storage;

import com.hms.common.crypto.FieldEncryptor;
import com.hms.common.exception.ResourceNotFoundException;
import com.hms.config.HmsProperties;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;
import org.springframework.util.StringUtils;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Map;
import java.util.UUID;

/**
 * Uploaded files (patient documents, bank slips): only real PDF, PNG and JPG files up to 10 MB are accepted, and
 * they are stored encrypted under random names.
 */
@Component
@RequiredArgsConstructor
public class SecureFileStore {

    public static final long MAX_BYTES = 10L * 1024 * 1024;

    private static final Map<String, String> ALLOWED_TYPES = Map.of(
            "pdf", "application/pdf", "png", "image/png", "jpg", "image/jpeg", "jpeg", "image/jpeg");

    private final FieldEncryptor encryptor;
    private final HmsProperties properties;

    /** A checked upload: cleaned file name, trusted content type and the bytes. */
    public record Checked(String name, String contentType, byte[] data) {
    }

    public static Checked check(MultipartFile file) {
        if (file == null || file.isEmpty()) {
            throw new IllegalArgumentException("File is empty");
        }
        String original = Path.of(StringUtils.cleanPath(String.valueOf(file.getOriginalFilename()))).getFileName().toString();
        String ext = StringUtils.getFilenameExtension(original);
        String contentType = ext == null ? null : ALLOWED_TYPES.get(ext.toLowerCase());
        if (contentType == null) {
            throw new IllegalArgumentException("Only PDF, PNG and JPG files are allowed");
        }
        if (file.getSize() > MAX_BYTES) {
            throw new IllegalArgumentException("Files can be at most 10 MB");
        }
        byte[] bytes;
        try {
            bytes = file.getBytes();
        } catch (IOException e) {
            throw new UncheckedIOException("Could not read file", e);
        }
        if (!matchesType(bytes, contentType)) {
            throw new IllegalArgumentException("The file content does not match its type. Only real PDF, PNG and JPG files are allowed");
        }
        return new Checked(original.length() > 255 ? original.substring(0, 255) : original, contentType, bytes);
    }

    /** Encrypts and saves the bytes; returns the random name to keep in the database. */
    public String save(String folder, byte[] data) {
        String stored = UUID.randomUUID().toString().replace("-", "");
        try {
            Path dir = dir(folder);
            Files.createDirectories(dir);
            Files.write(dir.resolve(stored), encryptor.encryptBytes(data));
        } catch (IOException e) {
            throw new UncheckedIOException("Could not store file", e);
        }
        return stored;
    }

    public byte[] read(String folder, String stored, String what, Long id) {
        try {
            return encryptor.decryptBytes(Files.readAllBytes(dir(folder).resolve(stored)));
        } catch (IOException e) {
            throw new ResourceNotFoundException(what, id);
        }
    }

    public void delete(String folder, String stored) {
        try {
            Files.deleteIfExists(dir(folder).resolve(stored));
        } catch (IOException ignored) {
            // The record is gone; an orphaned encrypted file is harmless and unreadable without its record.
        }
    }

    private Path dir(String folder) {
        return Path.of(properties.storage().uploadDir()).resolve(folder).toAbsolutePath().normalize();
    }

    /** Checks the file's leading bytes so a renamed file (e.g. an .exe called .pdf) is refused. */
    public static boolean matchesType(byte[] b, String contentType) {
        return switch (contentType) {
            case "application/pdf" -> startsWith(b, 0x25, 0x50, 0x44, 0x46, 0x2D);            // %PDF-
            case "image/png" -> startsWith(b, 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A);
            case "image/jpeg" -> startsWith(b, 0xFF, 0xD8, 0xFF);
            default -> false;
        };
    }

    private static boolean startsWith(byte[] b, int... sig) {
        if (b.length < sig.length) {
            return false;
        }
        for (int i = 0; i < sig.length; i++) {
            if ((b[i] & 0xFF) != sig[i]) {
                return false;
            }
        }
        return true;
    }
}
