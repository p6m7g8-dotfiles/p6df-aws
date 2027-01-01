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

	# HOME is a throwaway directory; the real HOME is never touched
	local tmp
	tmp=$(mktemp -d)
	mkdir -p "$tmp/home/.claude/skills"

	(
		HOME="$tmp/home"
		P6_DFZ_SRC_DIR="$tmp/src"
		P6_DFZ_SRC_P6M7G8_DOTFILES_DIR="$p6df_root"
		. "$P6_AWS_T_MODULE_DIR/init.zsh"
		p6df::modules::aws::home::symlinks
	) >/dev/null 2>&1

	local home="$tmp/home"

	p6_test_setup "5"

	p6_test_start "HOME .aws is a real folder, not a link"
	(
		local kind=real
		[ -L "$home/.aws" ] && kind="link"
		p6_test_assert_eq "$kind" "real" "HOME .aws is real"
		p6_test_assert_dir_exists "$home/.aws" "HOME .aws exists"
	)
	p6_test_finish

	p6_test_start "HOME .aws/cli is a real folder"
	(
		local kind=real
		[ -L "$home/.aws/cli" ] && kind="link"
		p6_test_assert_eq "$kind" "real" "HOME .aws/cli is real"
	)
	p6_test_finish

	p6_test_start "cli/alias is a link into the module"
	(
		p6_test_assert_eq "$(readlink "$home/.aws/cli/alias")" "$p6df_root/p6df-aws/share/.aws/cli/alias" "alias link target"
	)
	p6_test_finish

	p6_test_start "only cli/alias is linked under HOME .aws"
	(
		local links
		local f
		links=""
		for f in "$home/.aws"/* "$home/.aws"/.[!.]* "$home/.aws/cli"/*; do
			[ -L "$f" ] && links="$links ${f#"$home"/.aws/}"
		done
		p6_test_assert_eq "$links" " cli/alias" "one link"
	)
	p6_test_finish

	p6_test_start "no credential path is linked"
	(
		local n=0
		[ -e "$home/.aws/credentials" ] && n=1
		[ -e "$home/.aws/cli/cache" ] && n=1
		[ -e "$home/.aws/sso" ] && n=1
		p6_test_assert_eq "$n" "0" "no credential paths"
	)
	p6_test_finish

	rm -rf "$tmp"

	p6_test_teardown
}

main "$@"
