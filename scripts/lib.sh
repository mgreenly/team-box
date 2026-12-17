# Shared by the scripts in this folder. Sourced, never run.
# shellcheck shell=bash
# shellcheck disable=SC2034

set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TAG_KEY=team-box-deployment
WORK=$(mktemp -d "${TMPDIR:-/tmp}/team-box.XXXXXX")
trap 'rm -rf "${WORK:?}"' EXIT

say() {
  printf '%s\n' "$*"
}

# Stop with a plain explanation and, when given, what to do next.
die() {
  printf '\nProblem: %s\n' "$1" >&2
  if [ $# -gt 1 ]; then printf 'What to do: %s\n' "$2" >&2; fi
  exit 1
}

# parse "options that take a value" "options that are flags" "$@"
# --some-name VALUE sets OPT_some_name=VALUE; a flag sets it to yes.
parse() {
  local values=" $1 " flags=" $2 " name var
  shift 2
  while [ $# -gt 0 ]; do
    case $1 in
      --help | -h) usage ;;
      --*) name=${1#--} ;;
      *) die "I did not understand '$1'." "Run this script with --help to see what it takes." ;;
    esac
    var=OPT_${name//-/_}
    if [[ $values == *" $name "* ]]; then
      [ $# -ge 2 ] || die "--$name needs a value after it."
      printf -v "$var" '%s' "$2"
      shift 2
    elif [[ $flags == *" $name "* ]]; then
      printf -v "$var" yes
      shift
    else
      die "This script has no option --$name." "Run it with --help to see what it takes."
    fi
  done
}

# Run the AWS CLI against the chosen profile and region. A failure that means
# "sign in again" is explained; any other is shown as AWS gave it.
aws_() {
  local code=0
  aws --profile "$PROFILE" --region "$REGION" --output text "$@" 2> "$WORK/aws-error" || code=$?
  if [ "$code" -ne 0 ]; then
    if grep -qiE 'expired|sso session|aws sso login|could not be found' "$WORK/aws-error"; then
      die "The sign-in to AWS for the profile '$PROFILE' is missing or has run out." \
        "Sign in again (for most profiles: aws sso login --profile $PROFILE), then repeat this step. See procedures/getting-ready.md."
    fi
    cat "$WORK/aws-error" >&2
  fi
  return "$code"
}

# ------------------------------------------------------------------- memory
#
# The checkout remembers how to reach the last deployment worked with, and
# nothing about it: the profile, the region and the deployment name, in a
# git-ignored file. Everything else is read from the account. The file is a
# convenience; options given on the command line win, and a fresh clone
# without it works the same with options.

MEMORY=$ROOT/.team-box.local

# Read the file, when there is one, into MEM_profile, MEM_region, MEM_deployment.
# It is parsed, never sourced, so it cannot run anything.
recall() {
  local key value
  MEM_profile="" MEM_region="" MEM_deployment=""
  [ -f "$MEMORY" ] || return 0
  while IFS='=' read -r key value; do
    case $key in
      profile | region | deployment) printf -v "MEM_$key" '%s' "$value" ;;
    esac
  done < "$MEMORY"
}

# Remember the deployment now in use. Called once it is known to exist.
remember() {
  printf 'profile=%s\nregion=%s\ndeployment=%s\n' "$PROFILE" "$REGION" "$DEPLOYMENT" > "$MEMORY.new" &&
    mv "$MEMORY.new" "$MEMORY"
}

# Forget the deployment now in use, when it is the one remembered.
forget() {
  recall
  if [ "$MEM_profile" = "$PROFILE" ] && [ "$MEM_region" = "$REGION" ] && [ "$MEM_deployment" = "$DEPLOYMENT" ]; then
    rm -f "$MEMORY"
  fi
}

# Check the options every script takes, and confirm the profile works.
# Sets PROFILE, REGION, DEPLOYMENT, BASE_STACK, MACHINE_STACK, ACCOUNT, CALLER.
# Without --profile, or with the remembered one, what is remembered fills in
# whatever the command line leaves out.
begin() {
  command -v aws >/dev/null || die "The AWS command line tool is not installed on this computer." "Follow procedures/getting-ready.md, then come back."
  recall
  if [ -n "${OPT_profile:-}" ] && [ "$OPT_profile" != "$MEM_profile" ]; then
    MEM_profile="" MEM_region="" MEM_deployment=""
  fi
  PROFILE=${OPT_profile:-$MEM_profile}
  [ -n "$PROFILE" ] || die "No AWS profile was given, and none is remembered." "Add --profile NAME. procedures/getting-ready.md explains how to get one."
  aws configure list-profiles 2>/dev/null | grep -qxF "$PROFILE" ||
    die "This computer has no AWS profile named '$PROFILE'." "List the profiles with: aws configure list-profiles. procedures/getting-ready.md explains how to make one."
  REGION=${OPT_region:-${MEM_region:-$(aws configure get region --profile "$PROFILE" 2>/dev/null || true)}}
  [ -n "$REGION" ] || die "The profile '$PROFILE' names no region, so I do not know where to work." "Add --region, such as --region us-east-1."
  DEPLOYMENT=${OPT_deployment:-${MEM_deployment:-team-box}}
  if [ -n "$MEM_profile" ]; then
    say "Using profile '$PROFILE', region $REGION, deployment '$DEPLOYMENT' (remembered in .team-box.local; options override it)."
  fi
  [[ $DEPLOYMENT =~ ^[a-z][a-z0-9-]{1,30}$ ]] ||
    die "'$DEPLOYMENT' cannot be a deployment name." "Use 2 to 31 lowercase letters, digits and dashes, starting with a letter."
  BASE_STACK=$DEPLOYMENT-base
  MACHINE_STACK=$DEPLOYMENT-machine
  local identity
  identity=$(aws_ sts get-caller-identity --query '[Account, Arn]') ||
    die "AWS did not accept the profile '$PROFILE'." "Check the profile works: aws sts get-caller-identity --profile $PROFILE"
  read -r ACCOUNT CALLER <<< "$identity"
}

# The version of this checkout, recorded with what it builds.
repo_version() {
  local version
  version=$(git -C "$ROOT" describe --always --dirty 2>/dev/null) || version=unknown
  echo "$version"
}

# ---------------------------------------------------------------- permissions

NEEDED_ACTIONS="
cloudformation:CreateStack cloudformation:DeleteStack cloudformation:DescribeStacks cloudformation:DescribeStackEvents
ec2:CreateVpc ec2:DeleteVpc ec2:CreateSubnet ec2:CreateInternetGateway ec2:AttachInternetGateway
ec2:CreateRouteTable ec2:CreateRoute ec2:AssociateRouteTable
ec2:CreateSecurityGroup ec2:AuthorizeSecurityGroupIngress ec2:CreateNetworkInterface
ec2:AllocateAddress ec2:AssociateAddress ec2:ReleaseAddress
ec2:CreateVolume ec2:AttachVolume ec2:DeleteVolume ec2:CreateLaunchTemplate
ec2:RunInstances ec2:TerminateInstances ec2:DescribeInstances ec2:DescribeInstanceTypes ec2:CreateTags
s3:CreateBucket s3:DeleteBucket s3:PutBucketVersioning s3:PutLifecycleConfiguration
s3:PutBucketPublicAccessBlock s3:PutEncryptionConfiguration
s3:PutObject s3:GetObject s3:ListBucketVersions s3:DeleteObjectVersion
iam:CreateRole iam:DeleteRole iam:PutRolePolicy iam:PassRole
iam:CreateInstanceProfile iam:AddRoleToInstanceProfile
secretsmanager:CreateSecret secretsmanager:GetSecretValue secretsmanager:DeleteSecret
ssm:PutParameter ssm:GetParameter ssm:GetParameters ssm:DeleteParameter
tag:GetResources
"

# Stop, before anything is created, when the profile lacks a permission the
# build needs. $1 is "dns" when a DNS record may be created.
check_permissions() {
  local actions=$NEEDED_ACTIONS source name denied
  [ "${1:-}" = dns ] && actions="$actions route53:ListHostedZones route53:ChangeResourceRecordSets"
  case $CALLER in
    *:root) return 0 ;;
    *:assumed-role/*)
      name=${CALLER#*:assumed-role/}
      name=${name%%/*}
      source=$(aws_ iam get-role --role-name "$name" --query Role.Arn) ||
        die "This profile may not look up its own role, so its permissions cannot be checked." \
          "Use a profile with administrator access to the account, or ask whoever runs the account to give this one such access."
      ;;
    *) source=$CALLER ;;
  esac
  # shellcheck disable=SC2086
  denied=$(aws_ iam simulate-principal-policy --policy-source-arn "$source" --action-names $actions \
    --query "EvaluationResults[?EvalDecision != 'allowed'].EvalActionName") ||
    die "This profile may not check its own permissions (it lacks iam:SimulatePrincipalPolicy)." \
      "Use a profile with administrator access to the account, or ask whoever runs the account to give this one such access."
  if [ -n "$denied" ]; then
    say ""
    say "This profile is not allowed to do everything the build needs. Missing:"
    # shellcheck disable=SC2086
    printf '  %s\n' $denied
    die "The profile '$PROFILE' lacks the permissions listed above. Nothing was created." \
      "Use a profile with administrator access to the account, or ask whoever runs the account to add these permissions, then start again."
  fi
}

# --------------------------------------------------------------------- stacks

# The state of a stack, or NONE when it does not exist.
stack_status() {
  local status
  if status=$(aws --profile "$PROFILE" --region "$REGION" --output text cloudformation describe-stacks \
    --stack-name "$1" --query 'Stacks[0].StackStatus' 2> "$WORK/aws-error"); then
    echo "$status"
  elif grep -q 'does not exist' "$WORK/aws-error"; then
    echo NONE
  else
    aws_ cloudformation describe-stacks --stack-name "$1" --query 'Stacks[0].StackStatus'
  fi
}

# Whether the machine stack is in a working state: built, or moved to
# another size since.
machine_ready() {
  case $(stack_status "$MACHINE_STACK") in
    CREATE_COMPLETE | UPDATE_COMPLETE) return 0 ;;
    *) return 1 ;;
  esac
}

stack_output() {
  aws_ cloudformation describe-stacks --stack-name "$1" --query "Stacks[0].Outputs[?OutputKey == '$2'].OutputValue | [0]"
}

stack_parameter() {
  aws_ cloudformation describe-stacks --stack-name "$1" --query "Stacks[0].Parameters[?ParameterKey == '$2'].ParameterValue | [0]"
}

# Wait until a stack reaches the wanted state. Fails when it settles in any
# other state or the time runs out. wait_stack NAME STATE SECONDS
wait_stack() {
  local name=$1 want=$2 limit=$3 start=$SECONDS status
  while :; do
    status=$(stack_status "$name")
    case $status in
      "$want") return 0 ;;
      *_IN_PROGRESS) ;;
      *) return 1 ;;
    esac
    [ $((SECONDS - start)) -lt "$limit" ] || return 1
    sleep 10
  done
}

# Why a stack failed, in AWS's words.
stack_failure() {
  aws_ cloudformation describe-stack-events --stack-name "$1" \
    --query "StackEvents[?contains(ResourceStatus, 'FAILED')].[LogicalResourceId, ResourceStatusReason]" | tail -n 5
}

# Print a JSON list of stack parameters from KEY VALUE pairs.
json_parameters() {
  local sep="" value
  printf '['
  while [ $# -gt 0 ]; do
    value=${2//\\/\\\\}
    value=${value//\"/\\\"}
    printf '%s{"ParameterKey":"%s","ParameterValue":"%s"}' "$sep" "$1" "$value"
    sep=,
    shift 2
  done
  printf ']\n'
}

# Update a stack with the template it already has, changing only the
# parameters given as KEY VALUE pairs. update_stack NAME KEY VALUE...
update_stack() {
  local name=$1 key sep="" value given
  shift
  given=" $* "
  {
    printf '['
    for key in $(aws_ cloudformation describe-stacks --stack-name "$name" --query 'Stacks[0].Parameters[].ParameterKey'); do
      if [[ $given == *" $key "* ]]; then
        value=$(echo " $* " | awk -v k="$key" '{ for (i = 1; i < NF; i++) if ($i == k) { print $(i + 1); exit } }')
        printf '%s{"ParameterKey":"%s","ParameterValue":"%s"}' "$sep" "$key" "$value"
      else
        printf '%s{"ParameterKey":"%s","UsePreviousValue":true}' "$sep" "$key"
      fi
      sep=,
    done
    printf ']\n'
  } > "$WORK/update.json"
  aws_ cloudformation update-stack --stack-name "$name" --use-previous-template \
    --parameters "file://$WORK/update.json" --capabilities CAPABILITY_IAM > /dev/null
  wait_stack "$name" UPDATE_COMPLETE 3600
}

delete_stack() {
  [ "$(stack_status "$1")" = NONE ] && return 0
  aws_ cloudformation delete-stack --stack-name "$1"
  wait_stack "$1" NONE 1800 || true
  [ "$(stack_status "$1")" = NONE ] ||
    die "AWS could not delete the stack '$1'." "Its reason: $(stack_failure "$1"). Fix that, then repeat this step."
}

# ------------------------------------------------------------------- settings

# Read what the deployment was built with from Parameter Store, into
# SET_<name> variables. Stops when the deployment does not exist.
load_settings() {
  local text key value
  [ "$(stack_status "$BASE_STACK")" != NONE ] ||
    die "There is no deployment named '$DEPLOYMENT' in account $ACCOUNT, region $REGION." \
      "Check the deployment name, the profile and the region. Setup creates a deployment: procedures/setup.md."
  text=$(aws_ ssm get-parameter --name "/team-box/$DEPLOYMENT/settings" --query Parameter.Value) ||
    die "The settings of '$DEPLOYMENT' could not be read from the account."
  while IFS='=' read -r key value; do
    [ -n "$key" ] || continue
    printf -v "SET_$key" '%s' "$value"
  done <<< "$text"
  ADDRESS=$(stack_output "$BASE_STACK" Address)
  BUCKET=$(stack_output "$BASE_STACK" Bucket)
  remember
}

# ------------------------------------------------------------------- the box

# Run a command on the box over SSH. box_ssh USER 'command'
# SSH_IDENTITY names another private key; SSH_STRICT=yes refuses a box whose
# identity is unknown or has changed.
box_ssh() {
  local user=$1 identity=${SSH_IDENTITY:-${OPT_ssh_key:-}}
  shift
  # shellcheck disable=SC2086
  ssh -o BatchMode=yes -o ConnectTimeout=20 -o "StrictHostKeyChecking=${SSH_STRICT:-accept-new}" \
    ${identity:+-i "$identity" -o IdentitiesOnly=yes} ${TEAM_BOX_SSH_OPTIONS:-} "$user@$ADDRESS" "$@"
}

# Run a command on the box as root, connecting as an admin.
box_sudo() {
  local as=${OPT_as:-$SET_admin_user}
  box_ssh "$as" "sudo $*"
}

# What to type after "ssh" to reach the box as a user: the name when this
# deployment owns its DNS record, the address otherwise.
connect_line() {
  local host=$ADDRESS
  if [ -n "${SET_domain:-}" ] && [ -n "${SET_hosted_zone:-}" ]; then host=$SET_domain; fi
  echo "ssh $1@$host"
}

# Stop unless the machine exists and an admin can get in.
need_box() {
  local as=${OPT_as:-$SET_admin_user}
  machine_ready ||
    die "The machine of '$DEPLOYMENT' is not running." "If it was destroyed or lost, bring it back with procedures/restore-box.md."
  box_ssh "$as" true 2> "$WORK/ssh-error" ||
    die "I could not connect to the box at $ADDRESS as '$as'. SSH said: $(tail -n 1 "$WORK/ssh-error")" \
      "Check that '$as' is an admin on the box and that this computer holds their SSH key. Use --as NAME for another admin and --ssh-key FILE for a key in an unusual place. Check too that this computer's address is inside the range allowed to connect ($SET_ssh_range)."
}

# Quote words for the box's shell.
quoted() {
  printf '%q ' "$@"
}

# ------------------------------------------------------------- build, destroy

# Create the machine stack and wait for the box to say it is ready.
# build_machine fresh|restore [ADMIN_USER ADMIN_KEY]
build_machine() {
  local mode=$1 admin_user=${2:-} admin_key=${3:-} arch image password url timeout=1800
  [ "$mode" = restore ] && timeout=43200

  arch=$(aws_ ec2 describe-instance-types --instance-types "$SET_instance_type" \
    --query 'InstanceTypes[0].ProcessorInfo.SupportedArchitectures[0]')
  case $arch in
    x86_64) image=/aws/service/debian/release/13/latest/amd64 ;;
    arm64) image=/aws/service/debian/release/13/latest/arm64 ;;
    *) die "The machine type '$SET_instance_type' runs on '$arch', which Debian publishes no image for." ;;
  esac

  say "Sending the box its files..."
  COPYFILE_DISABLE=1 tar -czf "$WORK/box.tar.gz" -C "$ROOT/box" . -C "$ROOT" skill
  aws_ s3 cp --quiet "$WORK/box.tar.gz" "s3://$BUCKET/payload/box.tar.gz"
  url=$(aws_ s3 presign "s3://$BUCKET/payload/box.tar.gz" --expires-in 3600)
  password=$(aws_ secretsmanager get-secret-value --secret-id "team-box/$DEPLOYMENT/backup-password" --query SecretString)

  (
    umask 077
    json_parameters \
      Deployment "$DEPLOYMENT" Mode "$mode" Image "$image" \
      InstanceType "$SET_instance_type" VolumeSize "$SET_volume_size" \
      SwapDisk "$SET_swap_disk" Swap "$SET_swap" UserSwap "$SET_user_swap" \
      UserMemory "$SET_user_memory" UserCores "$SET_user_cores" \
      Interface "$(stack_output "$BASE_STACK" Interface)" Zone "$(stack_output "$BASE_STACK" Zone)" \
      BoxProfile "$(stack_output "$BASE_STACK" BoxProfile)" Bucket "$BUCKET" \
      BackupPassword "$password" PayloadUrl "$url" \
      AdminUser "$admin_user" AdminKey "$admin_key" \
      DefaultQuota "$SET_default_quota" Web "${SET_web:-no}" Domain "${SET_domain:-}" \
      RepoVersion "$(repo_version)" ReadyTimeout "$timeout" \
      > "$WORK/machine.json"
  )

  say "Building the machine. This takes 5 minutes or more, a restart included..."
  aws_ cloudformation create-stack --stack-name "$MACHINE_STACK" \
    --template-body "file://$ROOT/templates/machine.yaml" --parameters "file://$WORK/machine.json" \
    --on-failure DO_NOTHING --tags "Key=$TAG_KEY,Value=$DEPLOYMENT" > /dev/null
  rm -f "$WORK/machine.json"
  if ! wait_stack "$MACHINE_STACK" CREATE_COMPLETE "$((timeout + 600))"; then
    say ""
    say "The machine did not come up. What AWS and the box reported:"
    stack_failure "$MACHINE_STACK" || true
    return 1
  fi
}

# Destroy the machine and its data volume. Everything needed to restore stays.
destroy_machine() {
  say "Destroying the machine and its data volume..."
  delete_stack "$MACHINE_STACK"
}

# Remove every object from the backup bucket, every version included.
empty_bucket() {
  local bucket=$1
  say "Deleting the backups, every version included..."
  while :; do
    aws_ s3api list-object-versions --bucket "$bucket" --max-items 500 --output json \
      --query '{Objects: [Versions, DeleteMarkers][][].{Key: Key, VersionId: VersionId}, Quiet: `true`}' > "$WORK/delete.json"
    grep -q '"Key"' "$WORK/delete.json" || break
    aws_ s3api delete-objects --bucket "$bucket" --delete "file://$WORK/delete.json" > /dev/null
  done
}

# Remove the record a box that serves web pages proves its names with, when
# one was left behind. The box removes it itself after each proof, so this
# finds one only when a proof was cut short. It is the one record of a
# deployment that no stack holds. Nothing here stops a teardown: a profile
# that may not list the zone's records leaves it to the check afterwards.
remove_proof_record() {
  local domain zone name value
  domain=$(stack_parameter "$BASE_STACK" Domain 2> /dev/null) || return 0
  zone=$(stack_parameter "$BASE_STACK" HostedZoneId 2> /dev/null) || return 0
  [ "$(stack_parameter "$BASE_STACK" Web 2> /dev/null || echo no)" != no ] || return 0
  [ -n "$domain" ] && [ "$domain" != None ] && [ -n "$zone" ] && [ "$zone" != None ] || return 0
  name=_acme-challenge.$domain.
  aws --profile "$PROFILE" --region "$REGION" --output json route53 list-resource-record-sets \
    --hosted-zone-id "$zone" --start-record-name "$name" --start-record-type TXT --max-items 1 \
    --query "ResourceRecordSets[?Name == '$name' && Type == 'TXT'] | [0]" > "$WORK/proof.json" 2> /dev/null || return 0
  grep -q '"Name"' "$WORK/proof.json" || return 0
  {
    printf '{"Changes":[{"Action":"DELETE","ResourceRecordSet":'
    cat "$WORK/proof.json"
    printf '}]}\n'
  } > "$WORK/proof-delete.json"
  aws --profile "$PROFILE" --region "$REGION" route53 change-resource-record-sets --hosted-zone-id "$zone" \
    --change-batch "file://$WORK/proof-delete.json" > /dev/null 2>&1 || true
}

# The names a deployment has in DNS that are still there: its own, the one
# for every name under it, and the record of the certificate's proof. Prints
# nothing when none is left, or when the deployment had no zone.
# dns_leftovers DOMAIN ZONE-ID
dns_leftovers() {
  local domain=$1 zone=$2
  [ -n "$domain" ] && [ -n "$zone" ] || return 0
  aws --profile "$PROFILE" --region "$REGION" --output text route53 list-resource-record-sets --hosted-zone-id "$zone" \
    --query "ResourceRecordSets[?Name == '$domain.' || Name == '\\052.$domain.' || Name == '_acme-challenge.$domain.'].[Name, Type]" 2> /dev/null |
    awk '{ print "DNS record " $1 " (" $2 ")" }'
  return 0
}

# Destroy everything the deployment owns.
destroy_everything() {
  local bucket
  destroy_machine
  if [ "$(stack_status "$BASE_STACK")" != NONE ]; then
    remove_proof_record
    bucket=$(stack_output "$BASE_STACK" Bucket)
    if [ -n "$bucket" ] && [ "$bucket" != None ]; then empty_bucket "$bucket"; fi
    say "Removing the address, the network, the password, the settings and the rest..."
    delete_stack "$BASE_STACK"
  fi
  forget
}

# List what in the account still carries the deployment's tag. Prints nothing
# when nothing is left. AWS can take a few minutes to forget deleted things,
# so entries that are already gone are dropped.
leftovers() {
  local arn region
  for region in "$REGION" us-east-1; do
    aws --profile "$PROFILE" --region "$region" --output text resourcegroupstaggingapi get-resources \
      --tag-filters "Key=$TAG_KEY,Values=$DEPLOYMENT" --query 'ResourceTagMappingList[].ResourceARN' 2> /dev/null |
      tr '\t' '\n'
    [ "$REGION" = us-east-1 ] && break
  done | sort -u | while read -r arn; do
    [ -n "$arn" ] || continue
    still_exists "$arn" && echo "$arn"
  done
  return 0
}

# Whether a tagged thing is really still there. Unknown kinds count as there.
still_exists() {
  local arn=$1 id=${1##*/} state
  case $arn in
    *:instance/*)
      state=$(aws_ ec2 describe-instances --instance-ids "$id" --query 'Reservations[].Instances[].State.Name' 2> /dev/null) || return 1
      [ -n "$state" ] && [ "$state" != terminated ]
      ;;
    *:volume/*) aws_ ec2 describe-volumes --volume-ids "$id" > /dev/null 2>&1 ;;
    *:vpc/*) aws_ ec2 describe-vpcs --vpc-ids "$id" > /dev/null 2>&1 ;;
    *:subnet/*) aws_ ec2 describe-subnets --subnet-ids "$id" > /dev/null 2>&1 ;;
    *:security-group/*) aws_ ec2 describe-security-groups --group-ids "$id" > /dev/null 2>&1 ;;
    *:network-interface/*) aws_ ec2 describe-network-interfaces --network-interface-ids "$id" > /dev/null 2>&1 ;;
    *:internet-gateway/*) aws_ ec2 describe-internet-gateways --internet-gateway-ids "$id" > /dev/null 2>&1 ;;
    *:route-table/*) aws_ ec2 describe-route-tables --route-table-ids "$id" > /dev/null 2>&1 ;;
    *:elastic-ip/*) aws_ ec2 describe-addresses --allocation-ids "$id" > /dev/null 2>&1 ;;
    *:launch-template/*) aws_ ec2 describe-launch-templates --launch-template-ids "$id" > /dev/null 2>&1 ;;
    arn:aws:s3:::*) aws_ s3api head-bucket --bucket "${arn##*:}" > /dev/null 2>&1 ;;
    *:secret:*) aws_ secretsmanager describe-secret --secret-id "$arn" --query 'DeletedDate' 2> /dev/null | grep -qx None ;;
    *:parameter/*) aws_ ssm get-parameter --name "/${arn#*:parameter/}" > /dev/null 2>&1 ;;
    *:role/*) aws_ iam get-role --role-name "$id" > /dev/null 2>&1 ;;
    *:instance-profile/*) aws_ iam get-instance-profile --instance-profile-name "$id" > /dev/null 2>&1 ;;
    *:stack/*) [ "$(stack_status "$arn")" != NONE ] && [ "$(stack_status "$arn")" != DELETE_COMPLETE ] ;;
    *) return 0 ;;
  esac
}

# ------------------------------------------------------------------ machines

DEFAULT_INSTANCE_TYPE=m7g.large

# What a machine type is, into M_arch, M_hypervisor, M_memory (MiB) and
# M_cores. Fails when the region does not offer it.
machine_info() {
  local info
  info=$(aws_ ec2 describe-instance-types --instance-types "$1" \
    --query 'InstanceTypes[0].[ProcessorInfo.SupportedArchitectures[0], Hypervisor, MemoryInfo.SizeInMiB, VCpuInfo.DefaultVCpus]' 2> /dev/null) ||
    return 1
  read -r M_arch M_hypervisor M_memory M_cores <<< "$info"
}

# Work out the figures for a machine with box/limits.awk, the same program
# the box runs, into F_<name>. figures MEMORY-MIB CORES SWAP USER-SWAP
# USER-MEMORY USER-CORES [SWAP-DISK]; each figure a number or "recommended".
figures() {
  local key value
  while IFS='=' read -r key value; do
    printf -v "F_$key" '%s' "$value"
  done < <(awk -f "$ROOT/box/limits.awk" -v kind=nominal -v memory="$1" -v cores="$2" \
    -v swap="$3" -v user_swap="$4" -v user_memory="$5" -v user_cores="$6" -v swap_disk="${7:-}")
}

# The plan as the admin reads it: how the machine divides. The same
# arguments, then the instance type.
plan() {
  awk -f "$ROOT/box/limits.awk" -v kind=nominal -v out=plan -v memory="$1" -v cores="$2" \
    -v swap="$3" -v user_swap="$4" -v user_memory="$5" -v user_cores="$6" -v swap_disk="${7:-}" -v type="${8:-}"
}

# Stop when a figure the admin gave is not a number or is out of its range,
# naming the range. Run after figures.
check_figures() {
  local name option bad problems=""
  [ "$F_too_small" = no ] ||
    die "'$1' is too small: after the 2 GB reserved for the system, less than 1 GB is left for people." "Choose a machine with at least 4 GB of memory."
  for name in swap user_swap user_memory user_cores; do
    bad=F_bad_$name
    option=--${name//_/-}
    [ -z "${!bad:-}" ] || problems="$problems $option must be ${!bad} on this machine."
  done
  [ -z "$problems" ] || die "${problems# }" "Choose a figure inside the range, or leave the option out to take the recommendation."
}

# Read a figure option: a number, or "recommended" when left out.
figure_option() {
  local value=${1:-recommended}
  [[ $value =~ ^([0-9]+(\.[0-9]{1,2})?|recommended)$ ]] ||
    die "'$value' is not a figure." "Give a number, such as 2 or 2.5, or leave the option out to take the recommendation."
  echo "$value"
}

# The figures the admin can choose, with their ranges and recommendations,
# for the agent to ask about.
show_figures() {
  local name label value is rec range
  for name in swap user_swap user_memory user_cores; do
    case $name in
      swap) label="How much swap, in GB (--swap)" ;;
      user_swap) label="The most swap one person can have, in GB (--user-swap)" ;;
      user_memory) label="The most memory one person can have, in GB (--user-memory)" ;;
      user_cores) label="The most cores one person can have (--user-cores)" ;;
    esac
    value=F_$name is=F_${name}_is rec=F_${name}_recommended range=F_${name}_range
    if [ "${!is}" = set ]; then
      say "  $label: ${!value}, as set. Recommended ${!rec}; allowed ${!range}."
    else
      say "  $label: ${!value}, the recommendation. Allowed ${!range}."
    fi
  done
}

# ----------------------------------------------------------------------- cost

# A rough monthly price for a machine type, in US dollars, or nothing when
# the type is not in this short list. Prices are on-demand in us-east-1 and
# differ a little by region. procedures/setup.md lists the same types.
machine_price() {
  case $1 in
    t3.medium) echo 30 ;; t3.large) echo 61 ;;
    t3.xlarge) echo 122 ;; t3.2xlarge) echo 243 ;;
    t4g.medium) echo 25 ;; t4g.large) echo 49 ;;
    t4g.xlarge) echo 98 ;; t4g.2xlarge) echo 196 ;;
    # General: 4 GB of memory for each core.
    m7g.medium) echo 30 ;; m7g.large) echo 60 ;; m7g.xlarge) echo 119 ;; m7g.2xlarge) echo 238 ;;
    m7g.4xlarge) echo 477 ;; m7g.8xlarge) echo 953 ;; m7g.12xlarge) echo 1430 ;; m7g.16xlarge) echo 1906 ;;
    m7i.large) echo 74 ;; m7i.xlarge) echo 147 ;; m7i.2xlarge) echo 294 ;; m7i.4xlarge) echo 589 ;;
    m7i.8xlarge) echo 1177 ;; m7i.16xlarge) echo 2355 ;;
    # Memory-heavy: 8 GB for each core.
    r7g.medium) echo 39 ;; r7g.large) echo 78 ;; r7g.xlarge) echo 156 ;; r7g.2xlarge) echo 313 ;;
    r7g.4xlarge) echo 625 ;; r7g.8xlarge) echo 1251 ;; r7g.12xlarge) echo 1876 ;; r7g.16xlarge) echo 2502 ;;
    r7i.large) echo 97 ;; r7i.xlarge) echo 193 ;; r7i.2xlarge) echo 386 ;; r7i.4xlarge) echo 773 ;;
    r7i.8xlarge) echo 1545 ;;
    # CPU-heavy: 2 GB for each core.
    c7g.large) echo 53 ;; c7g.xlarge) echo 106 ;; c7g.2xlarge) echo 212 ;; c7g.4xlarge) echo 423 ;;
    c7g.8xlarge) echo 847 ;; c7g.16xlarge) echo 1694 ;;
    c7i.large) echo 65 ;; c7i.xlarge) echo 130 ;; c7i.2xlarge) echo 261 ;; c7i.4xlarge) echo 521 ;;
    c7i.8xlarge) echo 1042 ;;
  esac
}
