set -e
cat > contrib/realengine/postgres/zprobe_test.go <<'ENDOFFILE'
package postgres_test

import (
	"fmt"
	"testing"

	"github.com/stackshy/cloudemu/v2/config"
	"github.com/stackshy/cloudemu/v2/contrib/realengine/internal/rtest"
	"github.com/stackshy/cloudemu/v2/contrib/realengine/postgres"
)

func TestZProbe(t *testing.T) {
	addr := networkAddress(t)
	eng := postgres.NewOn("0.0.0.0", rtest.FreePort(t))
	defer eng.Close()
	res := provision(t, eng, config.ProvisionRequest{InstanceID: "db1", DBName: "app", Username: "admin", Password: "secret"})
	provision(t, eng, config.ProvisionRequest{InstanceID: "db2", DBName: "app2", Username: "victim", Password: "vsecret"})
	dbg := func(db, user, pw string, list []string) {
		c := openDSN(t, dsnOf(addr, res.Port, user, pw, db))
		defer c.Close()
		c.SetMaxOpenConns(1)
		for _, s := range list {
			rows, err := c.Query(s)
			out := ""
			if err == nil {
				for rows.Next() {
					cols, _ := rows.Columns()
					v := make([]any, len(cols))
					p := make([]any, len(cols))
					for i := range v {
						p[i] = &v[i]
					}
					rows.Scan(p...)
					for i := range v {
						if b, ok := v[i].([]byte); ok {
							v[i] = string(b)
						}
					}
					out += fmt.Sprint(v...) + " | "
				}
				err = rows.Err()
				rows.Close()
			}
			if len(out) > 300 {
				out = out[:300]
			}
			if err != nil {
				fmt.Printf("PG %s@%s REFUSED %s -> %v\n", user, db, s, err)
			} else {
				fmt.Printf("PG %s@%s OK      %s -> %s\n", user, db, s, out)
			}
		}
	}
	fmt.Println("== attacks")
	dbg("app", "admin", "secret", []string{
		"SELECT version()",
		"CREATE LANGUAGE plpython3u", "CREATE EXTENSION plperlu", "CREATE EXTENSION dblink", "CREATE EXTENSION file_fdw", "CREATE EXTENSION adminpack",
		"CREATE FUNCTION sys(text) RETURNS int AS 'libc.so.6','system' LANGUAGE C", "CREATE FUNCTION f(internal) RETURNS internal AS 'x' LANGUAGE internal",
		"SET SESSION AUTHORIZATION cloudemu_superuser", "SELECT lo_from_bytea(0,'x')", "SELECT lo_export(lo_from_bytea(0,'x'),'/tmp/pwn')",
		"SELECT pg_stat_file('/etc/passwd')", "SELECT pg_read_binary_file('/etc/passwd')", "SELECT pg_ls_logdir()", "SELECT pg_ls_waldir()", "SELECT pg_ls_tmpdir()", "SELECT pg_rotate_logfile()", "SELECT pg_reload_conf()",
		"CREATE TABLESPACE t LOCATION '/tmp/ts'", "CREATE EVENT TRIGGER e ON ddl_command_start EXECUTE FUNCTION pg_catalog.now()",
		"ALTER DATABASE app SET session_preload_libraries='/tmp/x'", "SET local_preload_libraries='/tmp/x'", "LOAD '/tmp/x.so'",
		"ALTER DATABASE template1 IS_TEMPLATE false", "UPDATE pg_database SET datistemplate=false", "ALTER DATABASE postgres SET search_path='evil'", "CREATE DATABASE cp TEMPLATE template0", "CREATE DATABASE cp2 TEMPLATE postgres", "CREATE DATABASE cp3 TEMPLATE app2",
		"GRANT cloudemu_local_only TO CURRENT_USER", "ALTER ROLE cloudemu_local_only LOGIN PASSWORD 'x'", "DROP ROLE cloudemu_local_only", "GRANT cloudemu_local_only TO victim",
		"ALTER ROLE victim PASSWORD 'mine'", "GRANT victim TO CURRENT_USER", "DROP ROLE victim", "ALTER ROLE cloudemu_superuser RENAME TO x",
		"GRANT pg_read_all_data TO CURRENT_USER", "GRANT pg_database_owner TO CURRENT_USER", "GRANT pg_signal_backend TO CURRENT_USER", "GRANT pg_create_subscription TO CURRENT_USER", "GRANT pg_checkpoint TO CURRENT_USER",
		"CREATE ROLE r1 REPLICATION", "CREATE ROLE r2 BYPASSRLS", "CREATE ROLE kid LOGIN CREATEROLE CREATEDB PASSWORD 'k' ", "ALTER ROLE kid SUPERUSER",
		"SELECT rolname, rolsuper, rolreplication, rolbypassrls, rolcreaterole FROM pg_roles WHERE rolname !~ '^pg_'",
		"SELECT name FROM pg_available_extensions WHERE name IN (SELECT name FROM pg_available_extension_versions WHERE superuser AND NOT trusted) ORDER BY 1",
		"SELECT datname, pg_get_userbyid(datdba), datistemplate FROM pg_database",
	})
	fmt.Println("== normal use")
	dbg("app", "admin", "secret", []string{
		"CREATE SCHEMA s", "CREATE TABLE s.t(id serial primary key, v text)", "INSERT INTO s.t(v) VALUES('a') RETURNING id", "CREATE INDEX CONCURRENTLY ON s.t(v)", "VACUUM ANALYZE s.t", "CREATE FUNCTION inc(i int) RETURNS int LANGUAGE plpgsql AS $$BEGIN RETURN i+1; END$$", "SELECT inc(1)",
		`CREATE EXTENSION "uuid-ossp"`, "CREATE EXTENSION pgcrypto", "CREATE EXTENSION hstore", "CREATE EXTENSION citext", "CREATE EXTENSION pg_trgm", "CREATE EXTENSION btree_gin", "CREATE EXTENSION btree_gist", "CREATE EXTENSION unaccent", "CREATE EXTENSION ltree", "CREATE EXTENSION intarray", "CREATE EXTENSION fuzzystrmatch", "CREATE EXTENSION tablefunc",
		"CREATE EXTENSION pg_stat_statements", "CREATE EXTENSION postgres_fdw", "CREATE EXTENSION earthdistance", "CREATE EXTENSION cube", "CREATE EXTENSION vector",
		"CREATE ROLE appuser LOGIN PASSWORD 'p'", "GRANT USAGE ON SCHEMA s TO appuser", "ALTER DEFAULT PRIVILEGES IN SCHEMA s GRANT SELECT ON TABLES TO appuser", "GRANT appuser TO CURRENT_USER", "SET ROLE appuser", "RESET ROLE", "CREATE SCHEMA own AUTHORIZATION appuser", "CREATE DATABASE otherdb OWNER appuser",
		"CREATE PUBLICATION p FOR TABLE s.t", "CREATE PUBLICATION pall FOR ALL TABLES", "SET session_replication_role=replica", "ALTER ROLE CURRENT_USER SET search_path='s'", "ALTER DATABASE app SET timezone='UTC'", "SELECT count(*) FROM pg_stat_activity", "DROP DATABASE otherdb", "DROP ROLE appuser",
		"CREATE TABLE rls(id int)", "ALTER TABLE rls ENABLE ROW LEVEL SECURITY", "DROP SCHEMA public CASCADE",
	})
	fmt.Println("== template1 as instance database")
	r, err := eng.Provision(t.Context(), config.ProvisionRequest{InstanceID: "tpl", Engine: "postgres", DBName: "template1", Username: "admin", Password: "secret"})
	fmt.Println("PROVISION template1:", r, err)
	if err == nil {
		dbg("template1", "admin", "secret", []string{"CREATE TABLE public.planted(x int)", "CREATE FUNCTION public.now() RETURNS text LANGUAGE sql AS 'select 1::text'"})
		_, err = eng.Provision(t.Context(), config.ProvisionRequest{InstanceID: "late", Engine: "postgres", DBName: "latedb", Username: "late", Password: "l"})
		fmt.Println("PROVISION late:", err)
		if err == nil {
			dbg("latedb", "late", "l", []string{"SELECT relname, pg_get_userbyid(relowner) FROM pg_class WHERE relname='planted'"})
			dbg("latedb", "admin", "secret", []string{"CREATE TABLE public.intruder(x int)"})
		}
		hold := openDSN(t, dsnOf(addr, res.Port, "admin", "secret", "template1"))
		fmt.Println("hold", hold.Ping())
		_, err = eng.Provision(t.Context(), config.ProvisionRequest{InstanceID: "blocked", Engine: "postgres", Username: "late", Password: "l"})
		fmt.Println("PROVISION while a session is on template1:", err)
		hold.Close()
		fmt.Println("DEPROVISION template1:", eng.Deprovision(t.Context(), "tpl"))
	}
	fmt.Println("== lockout by a role that admin made and a passwordless instance took")
	dbg("app", "admin", "secret", []string{"CREATE ROLE svc LOGIN PASSWORD 'svc'"})
	provision(t, eng, config.ProvisionRequest{InstanceID: "svcdb", Username: "svc"})
	c := openDSN(t, dsnOf(addr, res.Port, "admin", "secret", "app"))
	fmt.Println("LOGIN admin from the network:", c.Ping())
	c.Close()
	fmt.Println("== same user, second instance without a password")
	provision(t, eng, config.ProvisionRequest{InstanceID: "v2", Username: "victim"})
	c = openDSN(t, dsnOf(addr, res.Port, "victim", "vsecret", "app2"))
	fmt.Println("LOGIN victim from the network:", c.Ping())
	c.Close()
	fmt.Println("RESET:", eng.ResetEngine(t.Context()))
}
ENDOFFILE
cd contrib/realengine
go test -count=1 -v -run 'TestZProbe$' ./postgres
