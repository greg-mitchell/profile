function claude --description 'claude with the Orion-Medicines settings overlay inside ~/projects/OrionMedicine'
    set -l org_dir (path dirname (path resolve (status filename)))
    if string match -q -- "$HOME/projects/OrionMedicine" "$PWD"; or string match -q -- "$HOME/projects/OrionMedicine/*" "$PWD"
        command claude --settings "$org_dir/settings.json" $argv
    else
        command claude $argv
    end
end
