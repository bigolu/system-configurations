#!/usr/bin/env -S nu --stdin

(
  tv
    --input-header 'Choose a Package'
    --preview-command r#'{replace:s/\\/\\/g|replace:s/"/\"/g|replace:s/^|$/"/g} | str substring ..-5 | nix-search --details --max-results 1 --name $in'#
)
