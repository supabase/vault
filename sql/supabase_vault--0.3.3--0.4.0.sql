ALTER FUNCTION vault.create_secret SECURITY INVOKER;
ALTER FUNCTION vault.update_secret SECURITY INVOKER;

-- check which users were granted vault.update_secret then
-- grant update/delete on table `vault.secrets` to user
DO $$
DECLARE
    user_record RECORD;
BEGIN

    FOR user_record IN 
	SELECT 
		grantor, 
		grantee,
		CASE 
			when is_grantable = 'YES' THEN 'WITH GRANT OPTION'
			else ''
		END AS grantable
	FROM information_schema.routine_privileges 
	WHERE specific_name in (
			SELECT proname || '_' || oid 
			FROM pg_proc 
			WHERE proname = 'update_secret' 
				AND proargnames = '{secret_id,new_secret,new_name,new_description,new_key_id}'
		)
		AND routine_schema  = 'vault'
		AND grantee NOT IN (SELECT rolname FROM pg_roles where rolsuper)

    LOOP
        EXECUTE format('SET ROLE %s;', user_record.grantor);
        EXECUTE format('GRANT update on table vault.secrets TO %s %s GRANTED BY %s;', user_record.grantee, user_record.grantable, user_record.grantor);
        EXECUTE format('RESET ROLE;');
    END LOOP;
END $$;

-- check which users were granted vault.create_secret then
-- grant insert on table `vault.secrets` to user
DO $$
DECLARE
    user_record RECORD;
BEGIN

    FOR user_record IN 
	SELECT 
		grantor, 
		grantee,
		CASE 
			when is_grantable = 'YES' THEN 'WITH GRANT OPTION'
			else ''
		END AS grantable
	FROM information_schema.routine_privileges 
	WHERE specific_name in (
			SELECT proname || '_' || oid 
			FROM pg_proc 
			WHERE proname = 'create_secret' 
				AND proargnames = '{new_secret,new_name,new_description,new_key_id}'
		)
		AND routine_schema  = 'vault' 
		AND grantee NOT IN (SELECT rolname FROM pg_roles where rolsuper)
    LOOP
        EXECUTE format('SET ROLE %s;', user_record.grantor);
        EXECUTE format('GRANT insert on table vault.secrets TO %s %s GRANTED BY %s', user_record.grantee, user_record.grantable, user_record.grantor);
        EXECUTE format('RESET ROLE;');

    END LOOP;
END $$;


GRANT ALL ON FUNCTION
  vault._crypto_aead_det_encrypt,
  vault._crypto_aead_det_decrypt,
  vault._crypto_aead_det_noncegen,
  vault.create_secret,
  vault.update_secret
TO PUBLIC;


CREATE TABLE vault.namespace (name pg_catalog.text UNIQUE NOT NULL, read_role pg_catalog.text NOT NULL, read_write_role pg_catalog.text NOT NULL);
INSERT INTO vault.namespace (name, read_role, read_write_role) VALUES ('', 'public', 'public');

ALTER TABLE vault.secrets ADD COLUMN namespace TEXT;
ALTER TABLE vault.secrets ADD CONSTRAINT namespacefk FOREIGN KEY (namespace) REFERENCES vault.namespace (name);


DROP FUNCTION vault.create_secret;
CREATE FUNCTION vault.create_secret(new_secret text
                                  , new_name text = CAST(NULL AS text)
                                  , new_description text = CAST('' AS text)
                                  , new_key_id uuid = CAST(NULL AS uuid)
				  , new_namespace text = CAST('' AS text))
RETURNS uuid
LANGUAGE plpgsql SET search_path TO 'pg_catalog', 'pg_temp'
AS $$
DECLARE
  rec record;
BEGIN
  INSERT INTO vault.secrets (secret, name, description, namespace)
  VALUES (
    new_secret,
    new_name,
    new_description,
    new_namespace
  )
  RETURNING * INTO rec;
  UPDATE vault.secrets s
  SET secret = pg_catalog.encode(vault._crypto_aead_det_encrypt(
    message := pg_catalog.convert_to(rec.secret, 'utf8'),
    additional := pg_catalog.convert_to(s.id::pg_catalog.text, 'utf8'),
    key_id := 0,
    context := 'pgsodium'::pg_catalog.bytea,
    nonce := rec.nonce
  ), 'base64')
  WHERE s.id OPERATOR(pg_catalog.=) rec.id;
  RETURN rec.id;
END
$$;


DROP FUNCTION vault.update_secret;
CREATE FUNCTION vault.update_secret(secret_id uuid
                                  , new_secret text = CAST(NULL AS text)
                                  , new_name text = CAST(NULL AS text)
                                  , new_description text = CAST(NULL AS text)
                                  , new_key_id uuid = CAST(NULL AS uuid)
				  , new_namespace text = CAST('' AS text))
RETURNS void
LANGUAGE plpgsql SET search_path TO 'pg_catalog', 'pg_temp'
AS $$
BEGIN
  UPDATE vault.secrets s
  SET
    secret = CASE WHEN new_secret IS NULL THEN s.secret
                  ELSE pg_catalog.encode(vault._crypto_aead_det_encrypt(
                    message := pg_catalog.convert_to(new_secret, 'utf8'),
                    additional := pg_catalog.convert_to(s.id::pg_catalog.text, 'utf8'),
                    key_id := 0,
                    context := 'pgsodium'::pg_catalog.bytea,
                    nonce := s.nonce
                  ), 'base64') END,
    name = coalesce(new_name, s.name),
    description = coalesce(new_description, s.description),
    updated_at = pg_catalog.now(),
    namespace = coalesce(new_namespace, s.namespace)
  WHERE s.id OPERATOR(pg_catalog.=) secret_id;
END
$$;

alter table vault.secrets enable row level security;

-- figure out policies
CREATE POLICY vault_secrets_read ON vault.secrets
FOR SELECT
USING (
	exists (
		SELECT
		FROM vault.namespace
		WHERE vault.namespace.name = namespace
			AND (
				pg_catalog.pg_has_role(current_user, pg_catalog.to_regrole(pg_catalog.quote_ident(vault.namespace.read_role))::pg_catalog.oid, 'member')
					OR vault.namespace.read_role OPERATOR(pg_catalog.=) 'public'
			)
	)
);

CREATE POLICY vault_secrets_read_write ON vault.secrets
USING (
	exists (
		SELECT
		FROM vault.namespace
		WHERE vault.namespace.name = namespace
			AND (
				pg_catalog.pg_has_role(current_user, pg_catalog.to_regrole(pg_catalog.quote_ident(vault.namespace.read_write_role))::pg_catalog.oid, 'member')
					OR vault.namespace.read_write_role OPERATOR(pg_catalog.=) 'public'
			)
	)
)
WITH CHECK ( 
	exists (
		SELECT
		FROM vault.namespace
		WHERE vault.namespace.name = vault.secrets.namespace
			AND (
				pg_catalog.pg_has_role(current_user, pg_catalog.to_regrole(pg_catalog.quote_ident(vault.namespace.read_write_role))::pg_catalog.oid, 'member')
					OR vault.namespace.read_write_role OPERATOR(pg_catalog.=) 'public'
			)
	)
);

-- Modify view to be security invoker
DROP VIEW vault.decrypted_secrets;
CREATE VIEW vault.decrypted_secrets 
WITH (security_invoker=true) AS
 SELECT id,
    name,
    description,
    secret,
    convert_from(vault._crypto_aead_det_decrypt(message => decode(secret, 'base64'::pg_catalog.text), additional => convert_to(id::pg_catalog.text, 'utf8'::pg_catalog.name), key_id => 0::pg_catalog.int8, context => '\x7067736f6469756d'::pg_catalog.bytea, nonce => nonce), 'utf8'::name) AS decrypted_secret,
    key_id,
    nonce,
    created_at,
    updated_at,
    namespace
   FROM vault.secrets s;

-- This is okay because we set view permissions to security invoker in prior statement
GRANT SELECT ON vault.decrypted_secrets TO public;

-- TODO we may want to change this
GRANT SELECT ON vault.namespace TO public;
