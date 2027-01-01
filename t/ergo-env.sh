# shellcheck shell=bash

# resolved at top level: inside a zsh function $0 is the function name
P6_AWS_T_MODULE_DIR=$(cd "$(dirname "$0")/.." && pwd)

main() {

	# Support CI (P6_DFZ_SRC_P6M7G8_DOTFILES_DIR=.) and local dev environments
	local p6df_root
	p6df_root="$(cd "${P6_DFZ_SRC_P6M7G8_DOTFILES_DIR:-.}" && pwd)"

	local p6common_dir="$p6df_root/p6common"
	. "$p6common_dir/lib/_bootstrap.sh"
	p6_bootstrap "$p6common_dir"

	local bin="$P6_AWS_T_MODULE_DIR/bin"

	# a stub aws on PATH that only records its arguments; it never reaches AWS
	local stub
	stub=$(mktemp -d)
	mkdir -p "$stub/bin" "$stub/home"
	cat >"$stub/bin/aws" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >>"$AWS_STUB_LOG"
if [ "$1 $2" = "sts get-caller-identity" ] && [ -n "${AWS_STUB_STS_ERR:-}" ]; then
  printf '%s\n' "$AWS_STUB_STS_ERR" >&2
  exit 255
fi
exit 0
EOF
	chmod 755 "$stub/bin/aws"

	# run NAME_VALUE... -- SCRIPT in a clean POSIX sh with only the stub on PATH
	P6_AWS_T_ENV="env -i HOME=$stub/home PATH=$stub/bin:/usr/bin:/bin AWS_STUB_LOG=$stub/aws.log"

	p6_test_setup "11"

	p6_test_start "ergo-env.sh and the wrappers have valid sh syntax"
	(
		p6_test_run "sh -n $bin/ergo-env.sh && sh -n $bin/pi-ergo && sh -n $bin/opencode-ergo"
		p6_test_assert_run_rc "syntax valid" 0
	)
	p6_test_finish

	p6_test_start "defaults: model, region, no profile"
	(
		p6_test_run "$P6_AWS_T_ENV sh -c '. $bin/ergo-env.sh; printf \"%s|%s|%s\n\" \"\$ERGO_MODEL\" \"\$AWS_REGION\" \"\${AWS_PROFILE-unset}\"'"
		p6_test_assert_run_ok "defaults" 0 "us.amazon.ergo-1.0|us-west-2|unset"
	)
	p6_test_finish

	p6_test_start "ERGO_ values win"
	(
		p6_test_run "$P6_AWS_T_ENV ERGO_MODEL=m1 ERGO_REGION=r1 ERGO_PROFILE=p1 sh -c '. $bin/ergo-env.sh; printf \"%s|%s|%s\n\" \"\$ERGO_MODEL\" \"\$AWS_REGION\" \"\$AWS_PROFILE\"'"
		p6_test_assert_run_ok "overrides" 0 "m1|r1|p1"
	)
	p6_test_finish

	p6_test_start "a profile drops static keys"
	(
		p6_test_run "$P6_AWS_T_ENV AWS_ACCESS_KEY_ID=k1 AWS_BEARER_TOKEN_BEDROCK=b1 ERGO_PROFILE=p1 sh -c '. $bin/ergo-env.sh; printf \"%s|%s\n\" \"\${AWS_ACCESS_KEY_ID-unset}\" \"\${AWS_BEARER_TOKEN_BEDROCK-unset}\"'"
		p6_test_assert_run_ok "keys dropped" 0 "unset|unset"
	)
	p6_test_finish

	p6_test_start "no profile keeps static keys"
	(
		p6_test_run "$P6_AWS_T_ENV AWS_ACCESS_KEY_ID=k1 sh -c '. $bin/ergo-env.sh; printf \"%s\n\" \"\${AWS_ACCESS_KEY_ID-unset}\"'"
		p6_test_assert_run_ok "keys kept" 0 "k1"
	)
	p6_test_finish

	p6_test_start "a quoted ~/ config file path expands to HOME"
	(
		p6_test_run "$P6_AWS_T_ENV ERGO_AWS_CONFIG_FILE='~/cfg' sh -c '. $bin/ergo-env.sh; printf \"%s\n\" \"\$AWS_CONFIG_FILE\"'"
		p6_test_assert_run_ok "tilde expanded" 0 "$stub/home/cfg"
	)
	p6_test_finish

	p6_test_start "sourcing never calls aws"
	(
		rm -f "$stub/aws.log"
		p6_test_run "$P6_AWS_T_ENV ERGO_PROFILE=p1 sh -c '. $bin/ergo-env.sh' && test ! -e $stub/aws.log"
		p6_test_assert_run_rc "no aws call" 0
	)
	p6_test_finish

	p6_test_start "login: a live session does not log in"
	(
		rm -f "$stub/aws.log"
		p6_test_run "$P6_AWS_T_ENV ERGO_PROFILE=p1 sh -c '. $bin/ergo-env.sh; ergo_env_login t' && cat $stub/aws.log"
		p6_test_assert_run_ok "sts only" 0 "sts get-caller-identity"
	)
	p6_test_finish

	p6_test_start "login: an expired SSO session logs in with the profile"
	(
		rm -f "$stub/aws.log"
		p6_test_run "$P6_AWS_T_ENV ERGO_PROFILE=p1 AWS_STUB_STS_ERR='Token has expired' sh -c '. $bin/ergo-env.sh; ergo_env_login t' 2>/dev/null; tail -1 $stub/aws.log"
		p6_test_assert_run_ok "sso login" 0 "sso login --profile p1"
	)
	p6_test_finish

	p6_test_start "login: any other failure is reported and returns 1"
	(
		rm -f "$stub/aws.log"
		p6_test_run "$P6_AWS_T_ENV AWS_STUB_STS_ERR='AccessDenied' sh -c '. $bin/ergo-env.sh; ergo_env_login t1'"
		p6_test_assert_run_rc "returns 1" 1
		p6_test_assert_contains "$(p6_test_run_stderr)" "t1: aws sts get-caller-identity failed" "error names the caller"
	)
	p6_test_finish

	p6_test_start "login: any other failure does not log in"
	(
		rm -f "$stub/aws.log"
		p6_test_run "$P6_AWS_T_ENV AWS_STUB_STS_ERR='AccessDenied' sh -c '. $bin/ergo-env.sh; ergo_env_login t1' 2>/dev/null; grep -c 'sso login' $stub/aws.log"
		p6_test_assert_run_ok "no sso login" 1 "0"
	)
	p6_test_finish

	rm -rf "$stub"

	p6_test_teardown
}

main "$@"
