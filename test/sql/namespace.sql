-- Setup, create users with usage on vault schema
CREATE ROLE no_rls_perms;
CREATE ROLE read_only;
CREATE ROLE read_write;

GRANT USAGE ON SCHEMA vault TO no_rls_perms;
GRANT USAGE ON SCHEMA vault TO read_only;
GRANT USAGE ON SCHEMA vault TO read_write;

GRANT ALL ON vault.secrets TO no_rls_perms;
GRANT ALL ON vault.secrets TO read_only;
GRANT ALL ON vault.secrets TO read_write;

GRANT SELECT ON vault.namespace TO no_rls_perms;
GRANT SELECT ON vault.namespace TO read_only;
GRANT SELECT ON vault.namespace TO read_write;

-- Create secret with non existent namespace, validate failures
SELECT FROM vault.create_secret(new_secret=>'test_secret', new_namespace=>'nonexistent');

-- Validate non superuser cant create new namespace
SET ROLE no_rls_perms;
INSERT INTO vault.namespace (name, read_role, read_write_role) VALUES ('test', 'read_only', 'read_write');
RESET ROLE;

-- create new namespace, different read only and read write role
INSERT INTO vault.namespace (name, read_role, read_write_role) VALUES ('test', 'read_only', 'read_write');

-- create duplicate namespace, expect failures
INSERT INTO vault.namespace (name, read_role, read_write_role) VALUES ('test', 'read_only2', 'read_write2');

-- Attempt to create secret with new namespace with read only role, expect failure
SET ROLE read_only;
SELECT FROM vault.create_secret(new_secret=>'test_secret', new_namespace=>'test');

-- Attempt to create secret with new namespace with read write role, expect success
SET ROLE read_write;
SELECT FROM vault.create_secret(new_secret=>'test_secret', new_namespace=>'test');

-- Attempt to read new secret with read only role, expect success
SET ROLE read_only;
SELECT FROM vault.decrypted_secrets;

-- Attempt to read new secret with read write role, expect success
SET ROLE read_write;
SELECT FROM vault.decrypted_secrets;

-- Attempt to read new secret with role with no permissions, expect no rows returned
SET ROLE no_rls_perms;
SELECT FROM vault.decrypted_secrets;

-- Teardown
RESET ROLE;

REVOKE USAGE ON SCHEMA vault FROM no_rls_perms;
REVOKE USAGE ON SCHEMA vault FROM read_only;
REVOKE USAGE ON SCHEMA vault FROM read_write;

REVOKE ALL ON vault.secrets FROM no_rls_perms;
REVOKE ALL ON vault.secrets FROM read_only;
REVOKE ALL ON vault.secrets FROM read_write;

REVOKE SELECT ON vault.namespace FROM no_rls_perms;
REVOKE SELECT ON vault.namespace FROM read_only;
REVOKE SELECT ON vault.namespace FROM read_write;

DROP ROLE no_rls_perms;
DROP ROLE read_only;
DROP ROLE read_write;
