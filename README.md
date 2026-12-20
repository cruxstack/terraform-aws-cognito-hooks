# terraform-aws-cognito-hooks

Terraform module to deploy Lambda functions for Amazon Cognito user pool
triggers that make their decisions with
[Rego](https://www.openpolicyagent.org/docs/policy-language) policies you
write.

## Features

- Allow or deny each sign-up with a policy you write
- Auto-confirm users and auto-verify email or phone numbers at sign-up
- Flag disposable email domains, and optionally verify addresses with SendGrid
- Passwordless-only user pools, with no password left to leak or guess
- Rotate passwords set before a cutoff, so exposed passwords stop working
- One pinned build of the hooks shared by every trigger

## Usage

```hcl
module "cognito_hooks" {
  source = "github.com/cruxstack/terraform-aws-cognito-hooks?ref=v2.x.x"

  presignup_hook_enabled        = true
  presignup_hook_policy_content = file("${path.module}/presignup.rego")
}

resource "aws_cognito_user_pool" "this" {
  name = "example"

  lambda_config {
    pre_sign_up = module.cognito_hooks.presignup_hook_lambda_fn_arn
  }
}
```

The machine running Terraform needs Docker and network access to GitHub. The
Lambdas run [cognito-hooks-go](https://github.com/cruxstack/cognito-hooks-go),
built from source at `hooks_version`, and each enabled hook gets its own
function and log group.

A policy that only allows `example.com` addresses:

```rego
package cognito_hook_presignup

import rego.v1

result := {"actions": actions}

actions contains "signup.allow"

# a denial wins over the allow
actions contains {"action": "signup.deny", "reason": "Sign-up is limited to example.com addresses."} if {
    not endswith(input.userAttributes.email, "@example.com")
}
```

A policy returns a list of
[actions](https://github.com/cruxstack/cognito-hooks-go/blob/v1.0.0/docs/policies.md#actions)
and must start with its `package` line. See the
[policy docs](https://github.com/cruxstack/cognito-hooks-go/blob/v1.0.0/docs/policies.md)
and
[example policies](https://github.com/cruxstack/cognito-hooks-go/tree/v1.0.0/examples/policies).

## Inputs

This module also accepts the [`cloudposse/label/null`](https://registry.terraform.io/modules/cloudposse/label/null/latest) context inputs, such as `name`, `tags` and `context`.

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `presignup_hook_enabled` | Whether or not the presignup hook is enabled. | `bool` | `false` | no |
| `presignup_hook_policy_content` | The PreSignUp Rego policy. It must start with 'package cognito_hook_presignup'. | `string` | `""` | no |
| `presignup_hook_email_verification_enabled` | Verify the user's email address with SendGrid before the policy runs. | `bool` | `false` | no |
| `presignup_hook_email_verification_for_trigger_sources` | PreSignUp trigger sources to verify the email address for: SignUp, AdminCreateUser, or ExternalProvider. | `list(string)` | `["SignUp"]` | no |
| `presignup_hook_email_verification_allowlist` | Email domains that are treated as valid without calling SendGrid. | `list(string)` | `[]` | no |
| `sendgrid_email_verification_api_key` | SendGrid API key with Email Address Validation access. Required when presignup_hook_email_verification_enabled is true. | `string` | `""` | no |
| `presignup_hook_disposable_email_domains` | Domains the presignup hook treats as disposable, with their subdomains, added to its built-in list of disposable email domains. For a few: Lambda limits a function's environment variables to 4 KB in total, so put more in presignup_hook_disposable_email_domains_content. Needs hooks_version v1.2.0 or later. | `list(string)` | `[]` | no |
| `presignup_hook_disposable_email_domains_content` | More domains for the presignup hook to treat as disposable, one per line; '#' starts a comment. The module packages them with the function, so the list can be long: up to about 96 KB, roughly 6,000 domains. Needs hooks_version v1.2.0 or later. | `string` | `""` | no |
| `postconfirmation_hook_enabled` | Whether or not the post confirmation hook is enabled. It replaces each newly confirmed native user's password with a random one, so users sign in with passwordless factors only. | `bool` | `false` | no |
| `postconfirmation_hook_policy_content` | Optional PostConfirmation Rego policy that returns the actions for each user, such as password.skip to keep a password. It must start with 'package cognito_hook_postconfirmation'. When empty, every native user's password is replaced. | `string` | `""` | no |
| `postconfirmation_hook_user_pool_arns` | ARNs of the user pools where the hook may set passwords. When empty, the hook may set passwords in any user pool in the account and region. | `list(string)` | `[]` | no |
| `preauthentication_hook_enabled` | Whether or not the pre authentication hook is enabled. It runs at each sign-in and carries out the features that are enabled, such as preauthentication_hook_password_rotation_enabled; with none, it lets every sign-in continue. Needs hooks_version v1.1.0 or later. | `bool` | `false` | no |
| `preauthentication_hook_policy_content` | Optional PreAuthentication Rego policy that returns the actions for each user, such as password.skip to keep a password. It must start with 'package cognito_hook_preauthentication'. When empty, every native, confirmed user's stale password is replaced. | `string` | `""` | no |
| `preauthentication_hook_password_rotation_enabled` | Whether or not the pre authentication hook rotates passwords. When a native user signs in, it replaces a password that the hooks haven't replaced since preauthentication_hook_rotate_before with a random one, so passwords exposed before then stop working. Creates the rotation table and grants the Cognito and DynamoDB permissions it needs. | `bool` | `false` | no |
| `preauthentication_hook_rotate_before` | Password rotation's cutoff, an RFC 3339 timestamp that has passed, such as '2026-11-01T00:00:00Z'. A password the hooks haven't replaced since then is replaced at the user's next sign-in, so moving it later replaces every password once more. Required when password rotation is enabled. | `string` | `""` | no |
| `preauthentication_hook_user_pool_arns` | ARNs of the user pools where password rotation may look up users and set passwords. When empty, it may do so in any user pool in the account and region. | `list(string)` | `[]` | no |
| `preauthentication_hook_rotation_table_name` | Name of an existing DynamoDB table, in the same account and region, for password rotation's records of when the hooks replaced each password. Its partition key must be 'sub', a string. When empty, the module creates the table when password rotation is enabled. | `string` | `""` | no |
| `hooks_version` | Git tag of cruxstack/cognito-hooks-go to build for the hook Lambdas. 'latest' builds its default branch, which can include breaking changes. The preauthentication hook needs v1.1.0 or later. | `string` | `"v1.0.0"` | no |
| `lambda_architecture` | Instruction set of the hook Lambdas: 'arm64' (Graviton, lower cost) or 'x86_64'. | `string` | `"arm64"` | no |
| `lambda_memory_size` | Memory of each hook Lambda, in MB, from 128 to 10240. Lambda allocates CPU in proportion to memory, so more memory can shorten cold starts and the time Cognito waits for a hook. | `number` | `128` | no |
| `service_log_level` | Log level of the hook Lambdas: 'debug', 'info', 'warn', or 'error'. 'debug' logs every event, including user attributes. | `string` | `"info"` | no |

See the [registry](https://registry.terraform.io/modules/cruxstack/cognito-hooks/aws/latest?tab=inputs)
for every input.

## Outputs

| Name | Description |
| --- | --- |
| `postconfirmation_hook_lambda_fn_arn` | ARN of the PostConfirmation Lambda, or an empty string when disabled. |
| `preauthentication_hook_lambda_fn_arn` | ARN of the PreAuthentication Lambda, or an empty string when disabled. |
| `preauthentication_hook_rotation_table_name` | Name of the password rotation table, or an empty string without password rotation. |
| `presignup_hook_lambda_fn_arn` | ARN of the PreSignUp Lambda, or an empty string when disabled. |

## Hooks

| Hook | What it does |
| --- | --- |
| [PreSignUp](https://github.com/cruxstack/cognito-hooks-go/blob/v1.0.0/docs/presignup.md) | Allows or denies each sign-up and sets Cognito's auto-confirm and auto-verify flags. Tells the policy whether the address is at a disposable email domain, and can check it with SendGrid first. |
| [PostConfirmation](https://github.com/cruxstack/cognito-hooks-go/blob/v1.0.0/docs/postconfirmation.md) | Replaces each newly confirmed user's password with a random one, for passwordless-only user pools. |
| [PreAuthentication](https://github.com/cruxstack/cognito-hooks-go/blob/v1.1.0/docs/preauthentication.md) | Runs at each sign-in and carries out the features you enable, such as password rotation. |

`hooks_version` defaults to `v1.0.0`. The PreAuthentication hook needs v1.1.0
or later, and disposable email domains need v1.2.0 or later. The module
checks this at plan time for `vX.Y.Z` tags.

## Disposable email domains

From `hooks_version` v1.2.0, the PreSignUp policy gets `input.emailDomain`,
which says whether the user's email domain is on the hook's built-in list of
disposable email domains. Add a few domains with
`presignup_hook_disposable_email_domains`, which becomes an environment
variable (Lambda limits those to 4 KB in total). Add more with
`presignup_hook_disposable_email_domains_content`, a file of up to about
96 KB that the module packages with the function.

```hcl
module "cognito_hooks" {
  source = "github.com/cruxstack/terraform-aws-cognito-hooks?ref=v2.x.x"

  hooks_version = "v1.2.0"

  presignup_hook_enabled                          = true
  presignup_hook_policy_content                   = file("${path.module}/presignup.rego")
  presignup_hook_disposable_email_domains         = ["temp.example.org"]
  presignup_hook_disposable_email_domains_content = file("${path.module}/disposable-email-domains.txt")
}
```

The file has one domain per line, and `#` starts a comment. An entry also
matches its subdomains. The lists only add domains; to let a listed domain
through, add a condition to your policy. The hook's
[docs](https://github.com/cruxstack/cognito-hooks-go/blob/v1.2.0/docs/presignup.md#disposable-email-domains)
cover matching, and its
[example policy](https://github.com/cruxstack/cognito-hooks-go/blob/v1.2.0/examples/policies/presignup/disposable.rego)
denies sign-ups at disposable domains.

## Passwordless user pools

Only enable the PostConfirmation hook on a user pool that allows a
passwordless first factor, such as `EMAIL_OTP`, or users can't sign in. The
Lambda role gets `cognito-idp:AdminSetUserPassword` on the pools in
`postconfirmation_hook_user_pool_arns`, or on every pool in the account and
region when that list is empty.

```hcl
module "cognito_hooks" {
  source = "github.com/cruxstack/terraform-aws-cognito-hooks?ref=v2.x.x"

  postconfirmation_hook_enabled        = true
  postconfirmation_hook_user_pool_arns = ["arn:aws:cognito-idp:us-east-1:123456789012:userpool/us-east-1_EXAMPLE"]
}

resource "aws_cognito_user_pool" "this" {
  name = "example"

  lambda_config {
    post_confirmation = module.cognito_hooks.postconfirmation_hook_lambda_fn_arn
  }
}
```

The policy is optional. Without one, every native user's password is
replaced. With `postconfirmation_hook_policy_content`, it can return
`password.skip` for some users, such as an end-to-end test app client.

Cognito doesn't run the trigger for users created with `AdminCreateUser`. The
hook's
[docs](https://github.com/cruxstack/cognito-hooks-go/blob/v1.0.0/docs/postconfirmation.md)
cover which users it reaches and the alarms to set up.

## Password rotation

The PreAuthentication hook runs at each sign-in, evaluates its optional
policy, and carries out the features you enable. With no feature enabled, it
lets every sign-in continue and gets no AWS permissions. You can attach it to
the user pool first and turn features on later without changing the pool.

Its one feature today is password rotation, which is off by default. With
`preauthentication_hook_password_rotation_enabled`, when a native, confirmed
user signs in, the hook replaces their password with a random one unless the
hooks have replaced it since `preauthentication_hook_rotate_before`. A
password exposed before then stops working, while users who sign in with a
passwordless factor notice nothing. Each password is replaced once, at the
user's first sign-in after the cutoff; moving the cutoff later replaces every
password once more. Password rotation needs the same passwordless first
factor as PostConfirmation.

```hcl
module "cognito_hooks" {
  source = "github.com/cruxstack/terraform-aws-cognito-hooks?ref=v2.x.x"

  hooks_version = "v1.1.0"

  preauthentication_hook_enabled                   = true
  preauthentication_hook_password_rotation_enabled = true
  preauthentication_hook_rotate_before             = "2026-11-01T00:00:00Z"
  preauthentication_hook_user_pool_arns            = ["arn:aws:cognito-idp:us-east-1:123456789012:userpool/us-east-1_EXAMPLE"]
}

resource "aws_cognito_user_pool" "this" {
  name = "example"

  lambda_config {
    pre_authentication = module.cognito_hooks.preauthentication_hook_lambda_fn_arn
  }
}
```

- Password rotation records when the hooks replaced each password in a
  DynamoDB table: on-demand, keyed by `sub`, encrypted with the AWS managed
  key, with point-in-time recovery. The module creates it, or uses the table
  in `preauthentication_hook_rotation_table_name`. When the PostConfirmation
  hook is enabled too, it records its replacements in the same table, so a
  new user doesn't get another password at their first sign-in.
- Turning password rotation off destroys a table the module created, and
  every password is replaced once more if you turn it on again.
- With password rotation, the Lambda role gets `cognito-idp:AdminGetUser` and
  `cognito-idp:AdminSetUserPassword` on the pools in
  `preauthentication_hook_user_pool_arns` (every pool in the account and
  region when empty), and `dynamodb:GetItem` and `dynamodb:PutItem` on the
  table.
- `preauthentication_hook_policy_content` can return `password.skip` for some
  users, such as end-to-end test accounts. Match them by `sub` or username,
  never by app client ID: a client without a secret has a public ID, so
  anyone could sign in through it and keep a leaked password working.
- Password rotation rejects a sign-in rather than let Cognito check an old
  password, for example when `AdminSetUserPassword` is throttled.

It hasn't been verified whether the new password applies to the sign-in that
triggered the replacement or only to the next one. The hook's
[docs](https://github.com/cruxstack/cognito-hooks-go/blob/v1.1.0/docs/preauthentication.md)
describe how to test this in a test user pool, and cover failure handling,
quotas and the alarms to set up.

## Upgrading

### v1 to v2

v2 runs
[cognito-hooks-go v1](https://github.com/cruxstack/cognito-hooks-go/blob/v1.0.0/docs/upgrading-to-v1.md),
which builds one binary for every hook and fails closed: a PreSignUp policy
that fails to evaluate now rejects the sign-up instead of allowing it.
Policies now return a list of actions (`{"actions": ["signup.allow"]}`
instead of `{"action": "allow"}`); its upgrade guide shows how to convert
them.

| v1 | v2 |
| --- | --- |
| `presignup_hook_version` (default `latest`) | `hooks_version` (pinned to `v1.0.0`) |
| `presignup_hook_force_rebuild_id` | `hooks_force_rebuild_id` |
| `presignup_hook_debug_enabled` | removed; use `service_log_level = "debug"` |
| `presignup_hook_email_verification_whitelist` | `presignup_hook_email_verification_allowlist` |

Other changes:

- The Lambdas run on `arm64` by default. Set
  `lambda_architecture = "x86_64"` to keep the v1 architecture.
- The PreSignUp Lambda's timeout is 5 seconds, the most Cognito waits for a
  trigger.
- `sendgrid_email_verification_api_key` is `sensitive`.

## License

Apache-2.0. See [LICENSE](LICENSE).
