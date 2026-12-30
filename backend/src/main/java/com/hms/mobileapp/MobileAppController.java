package com.hms.mobileapp;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.io.FileSystemResource;
import org.springframework.core.io.Resource;
import org.springframework.http.CacheControl;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

import java.io.IOException;
import java.net.URI;
import java.nio.file.Files;
import java.nio.file.Path;

/**
 * The Android app, downloaded from the home page. Only the one file named in the settings is ever sent, and it is
 * read at each request, so a newly built app is offered without restarting the server. A hosted server has no such
 * file: there the download goes to the address in the settings.
 */
@RestController
@RequestMapping("/api/public/mobile-app")
public class MobileAppController {

    static final MediaType APK = MediaType.parseMediaType("application/vnd.android.package-archive");

    private final Path apk;
    private final URI url;

    public MobileAppController(@Value("${hms.mobile-app.apk:}") String apk,
                               @Value("${hms.mobile-app.url:}") String url) {
        this.url = url.isBlank() ? null : URI.create(url.trim());
        this.apk = apk.isBlank() ? null : Path.of(apk.trim()).toAbsolutePath().normalize();
    }

    /** Whether there is an app to download; the home page shows its button only then. Size 0 means not known. */
    public record MobileAppInfo(boolean available, long sizeBytes) {
    }

    @GetMapping
    public MobileAppInfo info() throws IOException {
        return present() ? new MobileAppInfo(true, Files.size(apk)) : new MobileAppInfo(url != null, 0);
    }

    @GetMapping("/download")
    public ResponseEntity<Resource> download() throws IOException {
        if (!present() && url != null) {
            return ResponseEntity.status(HttpStatus.FOUND).location(url).build();
        }
        if (!present()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND,
                    "The Android app is not available for download at the moment.");
        }
        return ResponseEntity.ok()
                .contentType(APK)
                .lastModified(Files.getLastModifiedTime(apk).toInstant())
                .cacheControl(CacheControl.noCache())
                .header(HttpHeaders.CONTENT_DISPOSITION,
                        ContentDisposition.attachment().filename("MediCare-HMS.apk").build().toString())
                .body(new FileSystemResource(apk));
    }

    private boolean present() {
        return apk != null && Files.isRegularFile(apk) && Files.isReadable(apk);
    }
}
