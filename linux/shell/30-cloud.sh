# shellcheck shell=bash
#==============================================================================
# AWS und Terraform/OpenTofu
#==============================================================================

#------------------------------------------------------------------------------
# AWS
#------------------------------------------------------------------------------
# Profil aus der AWS-Config waehlen und als AWS_PROFILE setzen.
aws_profile() {
    local config_file="${AWS_CONFIG_FILE:-${HOME}/.aws/config}" profile
    if [ ! -f "${config_file}" ]; then
        __error "AWS config file not found at: ${config_file}"
        return 1
    fi
    profile=$(sed -n -e 's/^\[profile \(.*\)\]$/\1/p' -e 's/^\[default\]$/default/p' "${config_file}" | fzf)
    if [ -n "${profile}" ]; then
        export AWS_PROFILE="${profile}"
        echo "AWS Profile set to: ${profile}"
    fi
}

# EC2-Instanz waehlen und per SSM verbinden.
aws_ec2_connect() {
    local tool instance
    for tool in aws fzf session-manager-plugin; do
        if ! command -v "${tool}" >/dev/null 2>&1; then
            __error "${tool} is not installed"
            return 1
        fi
    done
    [ -n "${AWS_PROFILE:-}" ] || aws_profile || return

    echo 'Fetching EC2 instances...'
    # Backticks sind JMESPath-Literale, keine Befehlsersetzung.
    # shellcheck disable=SC2016
    instance=$(aws ec2 describe-instances \
        --filters 'Name=instance-state-name,Values=pending,running,stopping,stopped' \
        --query 'Reservations[*].Instances[*].[InstanceId,Tags[?Key==`Name`].Value|[0],State.Name,PrivateIpAddress]' \
        --output text \
        | column -t \
        | fzf --header='Select EC2 Instance (ID | Name | State | Private IP)' \
        | awk '{print $1}')
    if [ -z "${instance}" ]; then
        echo 'No instance selected'
        return 1
    fi

    echo "Starting SSM session for instance: ${instance}"
    aws ssm start-session \
        --target "${instance}" \
        --document-name AWS-StartInteractiveCommand \
        --parameters command="bash -l"
}

#------------------------------------------------------------------------------
# Terraform / OpenTofu
#------------------------------------------------------------------------------
# Plaene heissen tfplan_<workspace>_<zeit> bzw. tfdestroy_<workspace>_<zeit>.
__tf() {
    if command -v terraform >/dev/null 2>&1; then
        terraform "$@"
    else
        tofu "$@"
    fi
}

__tf_require_init() {
    if [ ! -d .terraform ]; then
        __error 'Not a Terraform directory or not initialized'
        return 1
    fi
}

tf_workspace() {
    __tf_require_init || return
    local workspace
    workspace=$(__tf workspace list | sed -e 's/^[* ] *//' -e '/^$/d' | fzf) || return
    __tf workspace select "${workspace}"
}

# Ressourcen im State durchsehen (lokaler oder entfernter State).
tf_state_view() {
    __tf_require_init || return
    __tf state list | fzf --preview "$(command -v terraform || command -v tofu) state show {}"
}

tf_plan() {
    __tf_require_init || return
    local workspace changes plan_file
    workspace=$(__tf workspace show)
    changes=$(git status -s 2>/dev/null)
    if [ -n "${changes}" ]; then
        __warning 'You have uncommitted changes:'
        printf '%s\n' "${changes}"
        __confirm 'Continue?' || return 1
    fi

    plan_file="tfplan_${workspace}_$(date +%Y%m%d_%H%M%S)"
    if ! __tf plan -out="${plan_file}"; then
        __error 'Plan failed!'
        return 1
    fi
    echo "Plan saved to: ${plan_file}"
    echo 'Plan summary:'
    __tf show -no-color "${plan_file}" | grep -E '^\s*[~+-]'
    if __confirm 'View full plan?'; then
        __tf show "${plan_file}" | less
    fi
}

tf_plan_view() {
    local plan
    plan=$(find . -maxdepth 1 -type f \( -name 'tfplan_*' -o -name 'tfdestroy_*' \) | sort -r \
        | fzf --preview "$(command -v terraform || command -v tofu) show -no-color {}") || return
    __tf show "${plan}" | less
}

# Neuesten Plan anwenden.
tf_apply() {
    local latest_plan
    latest_plan=$(find . -maxdepth 1 -type f -name 'tfplan_*' -printf '%T@ %p\n' | sort -n | tail -1 | cut -d ' ' -f 2-)
    if [ -z "${latest_plan}" ]; then
        __error 'No plan files found'
        return 1
    fi
    echo "Found latest plan: ${latest_plan}"
    __confirm 'Apply this plan?' && __tf apply "${latest_plan}"
}

# Destroy mit mehrfacher Bestaetigung, bei "prod" noch einmal extra.
tf_destroy() {
    __tf_require_init || return
    local workspace confirmation destroy_plan
    workspace=$(__tf workspace show)

    __warning "You are about to destroy infrastructure in workspace: ${workspace}"
    printf 'Type the workspace name to confirm: '
    read -r confirmation
    if [ "${confirmation}" != "${workspace}" ]; then
        echo 'Abort: Workspace name does not match'
        return 1
    fi

    case "${workspace}" in
        *[Pp][Rr][Oo][Dd]*)
            __warning 'This appears to be a production workspace!'
            printf "Type 'yes-destroy-production' to confirm: "
            read -r confirmation
            if [ "${confirmation}" != 'yes-destroy-production' ]; then
                echo 'Abort: Production destroy not confirmed'
                return 1
            fi
            ;;
    esac

    destroy_plan="tfdestroy_${workspace}_$(date +%Y%m%d_%H%M%S)"
    if ! __tf plan -destroy -out="${destroy_plan}"; then
        __error 'Plan failed!'
        return 1
    fi
    echo "Destroy plan saved to: ${destroy_plan}"
    echo 'Resources to be destroyed:'
    __tf show -no-color "${destroy_plan}" | grep -E '^\s*-'

    printf 'Review the destroy plan? [Y/n] '
    read -r confirmation
    case "${confirmation}" in
        [nN]) ;;
        *) __tf show "${destroy_plan}" | less ;;
    esac

    printf "Proceed with destroy? Type 'destroy' to confirm: "
    read -r confirmation
    if [ "${confirmation}" = 'destroy' ]; then
        echo 'Executing destroy plan...'
        __tf apply "${destroy_plan}"
    else
        echo 'Destroy aborted'
        return 1
    fi
}
