package com.hms.patient;

import com.hms.common.storage.SecureFileStore;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

/** Uploaded files must really be the type their name claims. */
class DocumentTypeCheckTest {

    @Test
    void acceptsRealPdfPngAndJpeg() {
        assertThat(SecureFileStore.matchesType("%PDF-1.7\n".getBytes(), "application/pdf")).isTrue();
        assertThat(SecureFileStore.matchesType(new byte[]{(byte) 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A, 0}, "image/png")).isTrue();
        assertThat(SecureFileStore.matchesType(new byte[]{(byte) 0xFF, (byte) 0xD8, (byte) 0xFF, (byte) 0xE0}, "image/jpeg")).isTrue();
    }

    @Test
    void refusesRenamedOrEmptyFiles() {
        assertThat(SecureFileStore.matchesType("MZ\u0090\u0000 executable".getBytes(), "application/pdf")).isFalse();
        assertThat(SecureFileStore.matchesType("%PDF-1.7".getBytes(), "image/png")).isFalse();
        assertThat(SecureFileStore.matchesType(new byte[0], "image/jpeg")).isFalse();
        assertThat(SecureFileStore.matchesType("%PDF-".getBytes(), "text/html")).isFalse();
    }
}
