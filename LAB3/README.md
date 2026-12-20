# ICA0024 Lab 3: Modularity — Smokeping latency probe module

A reusable, tested and versioned Terraform module that deploys a
[Smokeping](https://oss.oetiker.ch/smokeping/) latency probe on AWS: one EC2
instance running the Smokeping container, with the targets to measure passed in
as an input. The consumer in [`infra/`](infra) deploys the module twice in
`eu-north-1` with different targets, so the two graphs compare latency to
Estonian services against latency to global ones.

The graded core is the chain **module → CI → releases → consumer**: the module
in [`modules/smokeping-probe/`](modules/smokeping-probe), the `lab3-ci` quality
gates, semver releases from the `lab3-release` workflow, and `infra/`, which
uses only a released version of the module.

## Architecture

```mermaid
flowchart LR
    src["modules/smokeping-probe"]

    subgraph ci["lab3-ci"]
        checks["fmt, validate, tflint,<br/>checkov, terraform test"]
    end

    subgraph rel["lab3-release"]
        tag["tag lab3-vX.Y.Z<br/>+ GitHub release"]
    end

    consumer["infra/<br/>source ?ref=lab3-vX.Y.Z"]

    subgraph aws["AWS eu-north-1"]
        est["karool-lab3-estonia<br/>EC2 + Smokeping container"]
        glob["karool-lab3-global<br/>EC2 + Smokeping container"]
    end

    ee["www.taltech.ee, www.err.ee,<br/>www.neti.ee, www.eesti.ee,<br/>DNS via 1.1.1.1"]
    world["1.1.1.1, 8.8.8.8,<br/>github.com, www.wikipedia.org,<br/>DNS via 8.8.8.8"]
    admin(("Admin IP"))

    src --> checks --> tag --> consumer
    consumer -->|module call| est & glob
    est -->|ping, DNS| ee
    glob -->|ping, DNS| world
    admin -->|"HTTP :80 only"| est & glob
```

Each probe has its own security group (port 80 from the admin IP only, no
SSH) and encrypted root volume. It is configured entirely at boot, so it has no
shell access and no IAM role.

## Layout

```
.github/workflows/
├── lab3-ci.yml               # quality gates on every push/PR touching LAB3/
└── lab3-release.yml          # manual: semver tag + GitHub release
LAB3/
├── modules/smokeping-probe/  # the module
│   ├── main.tf               # AMI lookup, EC2 instance
│   ├── security_group.tf     # port 80 from allowed_web_cidrs, egress
│   ├── variables.tf          # inputs + validation
│   ├── outputs.tf
│   ├── versions.tf
│   ├── templates/            # user_data, Smokeping Targets and Probes
│   ├── tests/smokeping_probe.tftest.hcl   # unit tests, mocked provider (CI)
│   ├── integration/          # real deploy + HTTP check (manual)
│   ├── .tflint.hcl
│   ├── README.md             # full interface documentation
│   └── CHANGELOG.md          # release notes, one section per version
├── infra/                    # consumer: two module calls pinned to a release
└── scripts/
    ├── check.sh              # same checks as lab3-ci, locally
    ├── integration-test.sh   # deploy a real probe, check its web UI, destroy it
    ├── release.sh            # run lab3-release, wait, bump infra/ to the new tag
    ├── deploy.sh             # detects your public IP, terraform apply
    └── destroy.sh
```

## Module interface

Full details (types, defaults, validation, outputs) are in the
[module README](modules/smokeping-probe/README.md).

| Input | Meaning |
|---|---|
| `name` | Prefix for every resource name, e.g. `karool-lab3-estonia` (required) |
| `targets` | Map of hosts to measure, keyed by name: `{ host, probe = "FPing" \| "DNS", lookup }` (required). Up to 2.x this was a list with a `name` field, which `infra/` still uses |
| `allowed_web_cidrs` | CIDRs allowed to open the web UI; no default, so never public by accident (required) |
| `instance_type` | EC2 type, default `t3.micro` |
| `ami_id` | Pin an AMI; default `null` looks up the latest Ubuntu 24.04 |
| `timezone` | Time zone for graph timestamps, default `Europe/Tallinn` |
| `tags` | Extra tags merged into every resource |
| `alert_email` | Address for status-check alerts; default `null` creates no alert resources |

**Open–closed principle.** `targets` is the single extension point: the module
is open for extension (a new target is a new entry in the consumer) and
closed for modification (the module code never changes for it).

**Fixed conventions** that consumers can't change, so they can't get them wrong:

- IMDSv2 only; encrypted `gp3` root volume.
- No shell access: no key pair, no port 22, no IAM role; the probe is configured
  entirely at boot.
- Web UI restricted to `allowed_web_cidrs`.
- Names derived from `name` (`<name>-sg` and the instance `Name` tag), so a
  unique `name` is all that's needed to avoid collisions.

## Quality gates (CI)

`lab3-ci` runs on every push and pull request that touches `LAB3/` or the Lab 3
workflows, and again before every release.

| Step | What it catches |
|---|---|
| `terraform fmt -check` | Style: formatting drift |
| `terraform validate` | Syntax and types: wrong references, argument names, variable types (module and `infra/`) |
| `tflint` | Provider mistakes: invalid instance types, deprecated syntax, unused declarations |
| `checkov` | Security policy: open ingress, unencrypted disks, IMDSv1, ... |
| `terraform test` | Module behaviour: 20 runs against a mocked AWS provider, no AWS credentials |
| Integration test (manual) | That the module really works: deploys a probe in AWS, asserts the web UI answers HTTP 200 with the probe's title, destroys it. `./scripts/integration-test.sh`; not in CI, which has no AWS credentials |

Four checkov findings are skipped inline, each with its reason in the code:

| Check | Why it's skipped |
|---|---|
| `CKV_AWS_126` detailed monitoring | Costs extra and isn't needed for a lab probe |
| `CKV_AWS_382` unrestricted egress | Probes reach arbitrary targets; `apt` and `docker pull` need the internet |
| `CKV_AWS_260` port 80 open to the world | The CIDRs come from a required, validated input that checkov can't resolve, so it assumes `0.0.0.0/0` |
| `CKV2_AWS_41` no IAM role on the instance | The probe calls no AWS APIs, and the student account can't manage instance profiles (see 2.0.0) |

Run the same checks locally with `./scripts/check.sh` (needs `terraform`,
[`tflint`](https://github.com/terraform-linters/tflint#installation) and
[`checkov`](https://www.checkov.io/2.Basics/Installing%20Checkov.html)).

## Releasing

### Release and deploy, end to end

1. **Change the module** in `modules/smokeping-probe/` and pick the bump
   (table below).
2. **Write the release notes:** add a `## [X.Y.Z] - YYYY-MM-DD` section at the
   top of [`CHANGELOG.md`](modules/smokeping-probe/CHANGELOG.md) and a row to
   the [Versions](#versions) table.
3. **Check locally:** `./scripts/check.sh`
4. **Push:** `git commit -am "..." && git push`. `lab3-ci` runs on the push
   (`gh run watch`).
5. **Release and bump `infra/`:** `./scripts/release.sh minor` (or `patch` /
   `major`). It starts `lab3-release`, waits for CI, tag and GitHub release,
   then bumps `?ref=` in both module calls to the new tag and validates.
6. **Push the bump:** `git commit -am "Deploy lab3-vX.Y.Z to infra" && git push`.
   `lab3-ci` validates `infra/` against the published tag.
7. **Deploy:** `./scripts/deploy.sh`. Read the plan before typing `yes`.
   For a patch or minor release, expect no instance replacement.

Without the script, step 5 is **Actions → lab3-release → Run workflow →**
choose the bump (or `gh workflow run lab3-release.yml -f bump=minor`). Then
`git pull --tags`, edit both `?ref=` in `infra/main.tf` and run
`terraform -chdir=infra init -upgrade`.

### What the release workflow does

The workflow reruns `lab3-ci`, computes the next version from the latest
`lab3-v*` tag, fails if the CHANGELOG has no section for it, then pushes the
tag and publishes a GitHub release with that section as release notes. Tags
are prefixed `lab3-` because tags are repo-wide and Labs 1 and 2 live in the
same repository.

| Bump | When |
|---|---|
| patch | Bug fix, same interface |
| minor | New optional feature, e.g. a new input with a default |
| major | Breaking interface change: removed or renamed input/output, new required input |

### Versions

| Tag | Change | Bump |
|---|---|---|
| `lab3-v1.0.0` | First release | major (first stable interface) |
| `lab3-v1.0.1` | Instance profile no longer tagged: the student account denies `iam:TagInstanceProfile`, so 1.0.0 failed to apply | patch (bug fix, same interface) |
| `lab3-v2.0.0` | IAM role / instance profile / SSM and `iam_role_name` output removed: the student account denies managing instance profiles, and the probe never needed AWS access | major (output removed, no shell) |
| `lab3-v2.1.0` | Optional `alert_email`: SNS topic + email subscription + CloudWatch `StatusCheckFailed` alarm, created only when set | minor (new optional feature, backwards compatible) |
| `lab3-v2.1.1` | `allowed_web_cidrs` rejects IPv6 during validation instead of failing at apply | patch (bug fix, same interface) |
| `lab3-v3.0.0` | `targets` is a map keyed by name (unique names by construction); migration note in the CHANGELOG | major (input type changed) |
| `lab3-v3.1.0` | New output `ami_id`: the AMI the probe really runs | minor (new output, backwards compatible) |
| `lab3-v3.2.0` | New tag `Runtime = "docker"` on every resource that supports tags | minor (new tag, backwards compatible) |
## Consuming and upgrading

`infra/` pins the module to a tag, never a branch:

```hcl
source = "git::https://github.com/KarlErikOol/ICA0024.git//LAB3/modules/smokeping-probe?ref=lab3-v3.2.0"
```

With "latest" (a branch), the module author can break your infrastructure with
their next push, and the same code deploys something different tomorrow. A tag
never moves, and its semver number tells you the upgrade risk before you take it.

To upgrade:

1. Bump `?ref=` in **both** module calls (`probe_estonia`, `probe_global`).
2. `terraform -chdir=infra init -upgrade` to download the new version.
3. Read the plan: for a minor or patch release expect no instance replacement.
4. Apply with `./scripts/deploy.sh`.

## Usage

Prerequisites (Linux or macOS shell; on Windows use WSL):

- **Terraform** ≥ 1.7: [install guide](https://developer.hashicorp.com/terraform/install)
- **AWS CLI v2**: [install guide](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html),
  logged in to the shared course account, e.g.
  `export AWS_PROFILE=taltech && aws sso login`, then check with `aws sts get-caller-identity`.

Deploy both probes (detects your public IP for `admin_cidr`, shows the plan,
asks for "yes"; add `-auto-approve` to skip):

```sh
./scripts/deploy.sh
terraform -chdir=infra output    # estonia_url, global_url, *_instance_id
```

Alerts are off by default (`alert_email = null`), because an alarm that emails
nobody only looks like monitoring. To turn them on, pass a real address and
click the confirmation link AWS sends. Don't commit it, the repo is public:

```sh
TF_VAR_alert_email=you@example.org ./scripts/deploy.sh
```

Open `estonia_url` and `global_url` in a browser. Smokeping measures in
5-minute rounds, so the graphs need a few rounds to show anything: **deploy at
least 30 minutes before a demo.**

There is no shell on the probes. If a UI doesn't come up, read the boot
(cloud-init / user_data) log:

```sh
aws ec2 get-console-output --instance-id <instance id> --latest --region eu-north-1 --output text
```

Tear down and verify nothing is left:

```sh
./scripts/destroy.sh
aws resourcegroupstaggingapi get-resources --tag-filters Key=Owner,Values=karool --region eu-north-1
aws ec2 describe-security-groups --filters 'Name=group-name,Values=karool-lab3-*' --query 'SecurityGroups[].GroupName' --region eu-north-1
```

Both lists should be empty.

## Design notes

- **Safe in a shared account.** The TalTech AWS account is shared with other
  students, so every name starts with `karool-` and every resource is tagged
  `Owner` and `Project`.
- **IAM in the student account.** Up to 1.0.1 the module created an IAM role and
  instance profile so a person could get a shell through SSM Session Manager.
  The shared account denies managing instance profiles: 1.0.0 failed on
  `iam:TagInstanceProfile`, 1.0.1 (profile untagged) on `iam:GetInstanceProfile`.
  The probe never needed it, since user_data configures everything at first
  boot, so 2.0.0 removes IAM entirely. Two empty instance profiles
  (`karool-lab3-estonia-profile`, `karool-lab3-global-profile`) and two roles
  without permissions (`karool-lab3-estonia-role`, `karool-lab3-global-role`)
  are left over, because `iam:DeleteInstanceProfile` and `iam:DeleteRole` are
  denied too. They are not in Terraform state, cost nothing, and only the
  account admin can remove them.
- **AMI lookup in the module.** AMI IDs differ per region and change with every
  Ubuntu release, so a hard-coded ID would break elsewhere and go stale. Later
  AMI changes are ignored, so a new Ubuntu image never replaces a running probe
  (and its graph history) by surprise.
- **CI needs no credentials.** The mocked provider tests the module's plan
  logic: validation, rendered config, security settings. A real apply is the
  consumer's job, in `infra/`.
- **Config at first boot.** user_data writes the Smokeping config once, so
  changing `targets` or `timezone` replaces the instance: it gets a new public
  IP and the graph history starts again.
- **Lightweight on purpose.** State is local; a team would use an S3 backend
  with locking. The default VPC and plain HTTP avoid network code, NAT costs
  and certificates.
