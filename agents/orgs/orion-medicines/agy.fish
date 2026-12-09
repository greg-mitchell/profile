function agy --description 'agy with the Orion-Medicines settings overlay inside ~/projects/OrionMedicine'
    set -l org_dir (path dirname (path resolve (status filename)))
    if string match -q -- "$HOME/projects/OrionMedicine" "$PWD"; or string match -q -- "$HOME/projects/OrionMedicine/*" "$PWD"
        set -l user_settings "$HOME/.gemini/antigravity-cli/settings.json"
        set -l jq_merge '
            (.[0] // {}) as $base |
            (.[1] // {}) as $ov |
            $ov |
            .permissions = (
                (($base.permissions // {}) * ($ov.permissions // {}))
                | if (($base.permissions.allow // null) != null or ($ov.permissions.allow // null) != null)
                  then .allow = ((($base.permissions.allow // []) + ($ov.permissions.allow // [])) | unique)
                  else . end
                | if (($base.permissions.ask // null) != null or ($ov.permissions.ask // null) != null)
                  then .ask = ((($base.permissions.ask // []) + ($ov.permissions.ask // [])) | unique)
                  else . end
                | if (($base.permissions.deny // null) != null or ($ov.permissions.deny // null) != null)
                  then .deny = ((($base.permissions.deny // []) + ($ov.permissions.deny // [])) | unique)
                  else . end
            )
        '
        set -l merged
        if test -s "$user_settings"
            set merged (jq -sc "$jq_merge" "$user_settings" "$org_dir/agy-settings.json")
        else
            set merged (printf '{}\n' | jq -sc "$jq_merge" - "$org_dir/agy-settings.json")
        end
        or return 1
        command agy --settings "$merged" $argv
    else
        command agy $argv
    end
end
