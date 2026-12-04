package app

import (
	"context"
	"errors"
	"fmt"
	"io"
	"strings"

	"lookly/internal/admin"
	"lookly/internal/auth"
	"lookly/internal/database"
)

const adminUsage = `usage: lookly admin create --email <e-mail> --name <name>
       lookly admin reset --email <e-mail>
The password comes from ADMIN_PASSWORD (at least 12 characters with a letter
and a digit, at most 72 bytes) and is never printed. create adds a Super
Admin; reset gives an admin a new password, asks for the authenticator again
at the next sign-in, re-enables them and ends their sessions.`

// adminOptions are the admin command's arguments.
type adminOptions struct {
	action, email, name string
}

func parseAdmin(args []string) (adminOptions, error) {
	var o adminOptions
	if len(args) == 0 || (args[0] != "create" && args[0] != "reset") {
		return o, errors.New("create or reset is required")
	}
	o.action = args[0]
	var haveName bool
	for i := 1; i < len(args); i++ {
		a := args[i]
		key, value, inline := strings.Cut(a, "=")
		if key != "--email" && key != "--name" {
			return o, fmt.Errorf("unknown argument %q", a)
		}
		if !inline {
			if i+1 == len(args) {
				return o, fmt.Errorf("%s needs a value", key)
			}
			i++
			value = args[i]
		}
		if key == "--email" {
			o.email = value
		} else {
			o.name, haveName = value, true
		}
	}
	email, ok := admin.NormalEmail(o.email)
	if !ok {
		return o, errors.New("--email is missing or not an e-mail address")
	}
	o.email = email
	switch {
	case o.action == "reset" && haveName:
		return o, errors.New("reset takes no --name")
	case o.action == "create":
		name, ok := admin.NormalName(o.name)
		if !ok {
			return o, fmt.Errorf("--name is missing or longer than %d characters", admin.MaxNameLength)
		}
		o.name = name
	}
	return o, nil
}

// adminCommand creates the first Super Admin or recovers an admin
// (docs/plan/B8.md). It needs the database only. Exit 0 ok, 1 a failure,
// 2 a usage or configuration error.
func adminCommand(ctx context.Context, args []string, getenv func(string) (string, bool), stdout, stderr io.Writer) int {
	opts, err := parseAdmin(args)
	if err != nil {
		fmt.Fprintf(stderr, "lookly admin: %v\n%s\n", err, adminUsage)
		return exitUsage
	}
	password, _ := getenv("ADMIN_PASSWORD")
	if !admin.AcceptablePassword(password) {
		fmt.Fprintf(stderr, "lookly admin: ADMIN_PASSWORD is missing, shorter than %d characters, lacks a letter or a digit, or is longer than 72 bytes\n", admin.MinPasswordLength)
		return exitUsage
	}
	_, pool, code := openDatabase(ctx, getenv, stderr, stderr)
	if pool == nil {
		return code
	}
	defer pool.Close()
	if !reachable(ctx, pool, stderr) {
		return exitFailure
	}
	admins := admin.New(admin.Config{Pool: pool, Hasher: auth.Bcrypt{}})

	if opts.action == "create" {
		_, err := admins.CreateSuperAdmin(ctx, opts.email, opts.name, password)
		switch {
		case errors.Is(err, admin.ErrAdminExists):
			fmt.Fprintf(stderr, "lookly admin: %s is already an admin; use lookly admin reset to give them a new password\n", opts.email)
			return exitFailure
		case err != nil:
			fmt.Fprintf(stderr, "lookly admin: %s\n", database.Describe(err))
			return exitFailure
		}
		fmt.Fprintf(stdout, "created Super Admin %s (password not shown); the authenticator is set at the first sign-in\n", opts.email)
		return 0
	}

	ended, err := admins.ResetByCommand(ctx, opts.email, password)
	switch {
	case errors.Is(err, admin.ErrNoAdmin):
		fmt.Fprintf(stderr, "lookly admin: %s is not an admin\n", opts.email)
		return exitFailure
	case err != nil:
		fmt.Fprintf(stderr, "lookly admin: %s\n", database.Describe(err))
		return exitFailure
	}
	fmt.Fprintf(stdout, "reset admin %s (password not shown): sessions ended %d; the authenticator is set again at the next sign-in\n", opts.email, ended)
	return 0
}
