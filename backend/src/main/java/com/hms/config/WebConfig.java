package com.hms.config;

import com.hms.audit.AuditInterceptor;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.io.Resource;
import org.springframework.http.CacheControl;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.ResourceHandlerRegistry;
import org.springframework.web.servlet.config.annotation.ViewControllerRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;
import org.springframework.web.servlet.resource.PathResourceResolver;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.concurrent.TimeUnit;

/**
 * Serves the Flutter web app (release build) from the same origin as the API, so the whole system runs on
 * one port. {@code /api/**} stays the REST API; everything else is a static file or falls back to index.html.
 */
@Configuration
public class WebConfig implements WebMvcConfigurer {

    private final AuditInterceptor auditInterceptor;
    private final String[] locations;

    public WebConfig(AuditInterceptor auditInterceptor, @Value("${hms.web.dir:../frontend/build/web}") String webDir) {
        this.auditInterceptor = auditInterceptor;
        String dir = webFolder(webDir).toAbsolutePath().normalize().toUri().toString();
        this.locations = new String[]{dir.endsWith("/") ? dir : dir + "/", "classpath:/static/"};
    }

    /**
     * The setting is relative to the backend folder. Started from the project folder (IntelliJ's own "HmsApplication"
     * entry does that), "../frontend" is one level too high, so the same path without "../" is tried as well.
     */
    static Path webFolder(String webDir) {
        Path dir = Path.of(webDir);
        if (!Files.isDirectory(dir) && !dir.isAbsolute() && dir.startsWith("..") && dir.getNameCount() > 1) {
            Path fromProject = dir.subpath(1, dir.getNameCount());
            if (Files.isDirectory(fromProject)) {
                return fromProject;
            }
        }
        return dir;
    }

    @Override
    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(auditInterceptor).addPathPatterns("/api/**");
    }

    @Override
    public void addViewControllers(ViewControllerRegistry registry) {
        registry.addViewController("/").setViewName("forward:/index.html");
    }

    @Override
    public void addResourceHandlers(ResourceHandlerRegistry registry) {
        // The release build is made with --web-content-hash: these file names change whenever their content
        // does, so the browser may keep them for a year.
        CacheControl year = CacheControl.maxAge(365, TimeUnit.DAYS).cachePublic().immutable();
        CacheControl day = CacheControl.maxAge(1, TimeUnit.DAYS).cachePublic();
        // A handler resolves the part of the path after its pattern's prefix, so folder patterns point at the folder.
        registry.addResourceHandler("/assets/**").addResourceLocations(in("assets/")).setCacheControl(year);
        registry.addResourceHandler("/main.dart.*.js").addResourceLocations(locations).setCacheControl(year);
        registry.addResourceHandler("/icons/**").addResourceLocations(in("icons/")).setCacheControl(day);
        registry.addResourceHandler("/favicon.png").addResourceLocations(locations).setCacheControl(day);
        // index.html, flutter_bootstrap.js and the CanvasKit engine keep fixed names: the browser revalidates them
        // on each load (a cheap 304 when unchanged). Unknown non-API paths fall back to index.html.
        registry.addResourceHandler("/**")
                .addResourceLocations(locations)
                .setCacheControl(CacheControl.noCache())
                .resourceChain(true)
                .addResolver(new SpaFallbackResolver());
    }

    private String[] in(String folder) {
        return java.util.Arrays.stream(locations).map(l -> l + folder).toArray(String[]::new);
    }

    private static final class SpaFallbackResolver extends PathResourceResolver {
        @Override
        protected Resource getResource(String resourcePath, Resource location) throws IOException {
            Resource found = super.getResource(resourcePath, location);
            if (found != null) {
                return found;
            }
            if (resourcePath.startsWith("api/") || resourcePath.contains(".")) {
                return null;
            }
            return super.getResource("index.html", location);
        }
    }
}
