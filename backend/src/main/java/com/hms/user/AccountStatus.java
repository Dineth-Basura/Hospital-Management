package com.hms.user;

/** Lifecycle of a login account. Staff self-registrations start as PENDING_APPROVAL. */
public enum AccountStatus {
    ACTIVE, PENDING_APPROVAL, REJECTED
}
