package com.hms.user;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.Optional;

public interface UserRepository extends JpaRepository<User, Long> {
    Optional<User> findByUsernameIgnoreCase(String username);

    Optional<User> findByEmailIgnoreCase(String email);

    Optional<User> findByGoogleSubject(String googleSubject);

    boolean existsByUsernameIgnoreCase(String username);

    boolean existsByEmailIgnoreCase(String email);

    @Query("""
            select u from User u where u.accountStatus = com.hms.user.AccountStatus.ACTIVE
            and (:role is null or u.role.name = :role)
            and (:q is null or lower(u.username) like lower(concat('%', :q, '%'))
                 or lower(u.fullName) like lower(concat('%', :q, '%'))
                 or lower(u.email) like lower(concat('%', :q, '%')))
            """)
    Page<User> search(@Param("q") String q, @Param("role") RoleName role, Pageable pageable);

    long countByRoleNameAndEnabledTrue(RoleName name);

    Page<User> findByAccountStatus(AccountStatus status, Pageable pageable);

    long countByAccountStatus(AccountStatus status);
}
