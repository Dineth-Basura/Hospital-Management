package com.hms.mobileapp;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.web.server.ResponseStatusException;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class MobileAppControllerTest {

    @TempDir
    Path dir;

    @Test
    void sendsTheAppAsADownload() throws IOException {
        Path apk = Files.write(dir.resolve("built.apk"), new byte[]{'P', 'K', 3, 4});
        var controller = new MobileAppController(apk.toString());

        assertThat(controller.info()).isEqualTo(new MobileAppController.MobileAppInfo(true, 4));
        var response = controller.download();
        assertThat(response.getHeaders().getContentType()).isEqualTo(MobileAppController.APK);
        assertThat(response.getHeaders().getContentDisposition().getFilename()).isEqualTo("MediCare-HMS.apk");
        assertThat(response.getBody().getContentAsByteArray()).containsExactly('P', 'K', 3, 4);
    }

    @Test
    void saysSoWhenThereIsNoApp() throws IOException {
        for (String missing : new String[]{"", dir.resolve("none.apk").toString(), dir.toString()}) {
            var controller = new MobileAppController(missing);
            assertThat(controller.info().available()).isFalse();
            assertThatThrownBy(controller::download).isInstanceOf(ResponseStatusException.class);
        }
    }
}
