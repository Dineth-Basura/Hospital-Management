package com.hms.common.crypto;

import jakarta.persistence.AttributeConverter;
import jakarta.persistence.Converter;

/**
 * Encrypts sensitive medical text columns at rest with AES-256-GCM.
 * The key is supplied by {@link FieldEncryptor}, configured from hms.security.data-encryption-key.
 */
@Converter
public class EncryptedStringConverter implements AttributeConverter<String, String> {

    @Override
    public String convertToDatabaseColumn(String attribute) {
        return attribute == null ? null : FieldEncryptor.get().encrypt(attribute);
    }

    @Override
    public String convertToEntityAttribute(String dbData) {
        return dbData == null ? null : FieldEncryptor.get().decrypt(dbData);
    }
}
