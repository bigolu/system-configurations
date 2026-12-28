module bigolu-widgets {
  const dir_placeholder = '{bigolu_dir}'

  export-env {
    $env.config.keybindings ++= [
      {
        name: widget_history
        modifier: control
        keycode: char_h
        mode: [emacs vi_insert vi_normal]
        event: {cmd: "widget history", send: ExecuteHostCommand}
      }
      {
        name: widget_directories
        modifier: alt
        keycode: char_d
        mode: [emacs vi_insert vi_normal]
        event: {cmd: "widget directories", send: ExecuteHostCommand}
      }
      {
        name: widget_files
        modifier: control
        keycode: char_f
        mode: [emacs vi_insert vi_normal]
        event: {cmd: "widget files", send: ExecuteHostCommand}
      }
      {
        name: widget_grep_all
        modifier: alt
        keycode: char_g
        mode: [emacs vi_insert vi_normal]
        event: {cmd: "widget grep-all", send: ExecuteHostCommand}
      }
      {
        name: widget_grep
        modifier: control
        keycode: char_g
        mode: [emacs vi_insert vi_normal]
        event: {cmd: "widget grep", send: ExecuteHostCommand}
      }
      {
        name: widget_grep_ast
        modifier: alt
        keycode: char_a
        mode: [emacs vi_insert vi_normal]
        event: {cmd: "widget grep-ast", send: ExecuteHostCommand}
      }
    ]

    $env.config.abbreviations.vw = 'widget variables'
    $env.config.abbreviations.mw = 'widget manpages'
    $env.config.abbreviations.pw = 'widget processes'
    $env.config.abbreviations.cdh = 'widget cd-history'
  }

  # Fuzzy search various collections
  export def widget [] { }

  export def --env "widget cd-history" [] {
    (
      tv
        --input-header 'cd History'
        --source-command 'zoxide query --list'
        --preview-command 'ls -la {replace:s/\\/\\/g|replace:s/"/\"/g|replace:s/^|$/"/g} | reject num_links inode accessed created size readonly type'
    )
    | if ($in | is-not-empty) {
      cd $in
    }
  }

  export def "widget history" [] {
    (
      tv
        --input-header 'Nushell History'
        # Separate entries by nul since they may span multiple lines.
        --source-command 'history | reverse | get command | uniq | str join (char nul)'
        --source-entry-delimiter '\0'
        --preview-command 'print {replace:s/\\/\\/g|replace:s/"/\"/g|replace:s/^|$/"/g}'
    )
    | str trim --right --char (char nul)
    | split row (char nul)
    | str join (char newline)
    | commandline edit --insert $in
  }

  export def "widget variables" [] {
    do {
      let env_vars = $env
      | columns
      | where $it != config
      | each {|name| { name: $name, value: ($env | get $name) } }

      let scope_vars = scope variables
      | upsert name { str substring 1.. }
      | select name value

      $env_vars ++ $scope_vars
    }
    | each {|var| $"($var.name)(char tab)($var.value)" }
    | str join (char nul)
    | (
      tv
        --input-header 'Nushell Variables'
        --source-entry-delimiter '\0'
        --source-display '{split:\t:0}'
        --preview-command 'print {split:\t:1|replace:s/\\/\\/g|replace:s/"/\"/g|replace:s/^|$/"/g}'
    )
    | str trim --right --char (char nul)
    | split row (char nul)
    | each { split row (char tab) | first }
    | str join ' '
    | commandline edit --insert $in
  }

  export def "widget directories" [] {
    (
      tv
        --input-header 'Directories'
        --source-command 'fd --strip-cwd-prefix --follow --hidden --type directory --type symlink'
        --preview-header 'Directory: {replace:s/\\/\\/g|replace:s/"/\"/g|replace:s/^|$/"/g}'
        --preview-command 'ls --short-names {replace:s/\\/\\/g|replace:s/"/\"/g|replace:s/^|$/"/g} | reject num_links? inode? accessed? created?'
    )
    | lines
    | each { to nuon }
    | str join " "
    | commandline edit --insert $in
  }

  export def "widget files" [] {

    # Custom actions can only be defined in file-based channels
    let cable_dir = (mktemp --directory)
    {
      metadata: {name: files}
      source: {
        command: 'fd --strip-cwd-prefix --follow --hidden --type file --type symlink'
      }
      preview: {
        command: r#'
          let command = [
            [bat --style plain --color always --paging=never]
            [timg -p kitty --center]
          ]
          | get (file --brief --mime-type {replace:s/\\/\\/g|replace:s/"/\"/g|replace:s/^|$/"/g} | str contains --ignore-case image | into int)

          run-external ...$command {replace:s/\\/\\/g|replace:s/"/\"/g|replace:s/^|$/"/g}
        '#
      }
      ui: {
        input_bar: {header: Files}
      }
      keybindings: {'alt-e': 'actions:edit'}
      actions: {
        edit: {
          description: 'Open in editor'
          mode: fork
          command: 'nvim {replace:s/\\/\\/g|replace:s/"/\"/g|replace:s/^|$/"/g}'
        }
      }
    }
    | to toml
    | save ([$cable_dir 'files.toml'] | path join)

    tv --cable-dir $cable_dir files
    | lines
    | each { to nuon }
    | str join " "
    | commandline edit --insert $in
  }

  export def "widget manpages" [] {
    let manpage = (
      tv
        --input-header 'Manpages'
        --source-command 'man -k .'
        --preview-command r#'
          let manpage = {replace:s/\\/\\/g|replace:s/"/\"/g|replace:s/^|$/"/g}
            # SYNC: parse
            | parse --regex '(?<name>^[^ ]*?)\s*\((?<section>.*?)\)\s+.*'
            | first
          man $manpage.section $manpage.name
        '#
    )
    | str trim --right --char (char newline)
    # SYNC: parse
    | parse --regex '(?<name>^[^ ]*?)\s*\((?<section>.*?)\)\s+.*'
    | first

    man $manpage.section $manpage.name
  }

  export def "widget grep-all" [] {
    (
      tv
        --input-header 'Text (All)'
        --ansi
        --source-command 'rga -Hn --no-heading --rga-cache-max-blob-len=10M "" . e> /dev/null'
        --source-output '{strip_ansi|split:\::0}'
        --preview-header '{strip_ansi|split:\::..2}'
        --preview-command 'bat --number --color=always {strip_ansi|split:\::0|replace:s/\\/\\/g|replace:s/"/\"/g|replace:s/^|$/"/g} --highlight-line {strip_ansi|split:\::1}'
        --preview-offset '{strip_ansi|split:\::1}'
        --preview-word-wrap
    )
    | lines
    | each { to nuon }
    | str join " "
    | commandline edit --insert $in
  }

  export def "widget processes" [] {
    let procs = (
      tv
        --input-header Processes
        --source-command 'ps --long | each {get user_id pid ppid name command | str join (char tab)} | str join (char newline)'
        --source-display '{split:\t:1..}'
        --source-output '{split:\t:0..2}'
        --preview-header '{split:\t:3}'
        --preview-command $"
          let proc = ps --long | where $it.pid == {split:\\t:1}
          print \($proc | transpose field value | where $it.field != environment)

          (
            if $nu.os-info.name == linux {
              '
                pstree --hide-threads --long --show-pids --unicode --show-parents --arguments {split:\t:1} |
                    rg --color always --passthru ("[^└|─]+,{split:\t:1}( .*|$)")
              '
            } else {
              '
                pstree -w -g 3 -p {split:\t:1} |
                    rg --color always --passthru (" 0*{split:\t:1} {split:\t:0} .*")
              '
            }
          )

          print \($proc.0?.environment? | table --expand)
        "
    )
    | from tsv --noheaders
    | rename user_id pid

    if ($procs | is-empty) {
      return
    }

    let signal = (
      tv
        --source-command '^kill -l'
        --input-header 'Signals (or Exit to Print PIDs)'
        --hide-preview
    )

    if ($signal | is-empty) {
      $procs | each { print $in.pid }
      return
    }

    print $"Sending SIG($signal) to the following processes: ($procs | get pid | str join ', ')"
    if ($procs | any {|proc| $proc.user_id == 0}) and not (is-admin) {
      sudo kill --signal $signal ...($procs | get pid)
    } else {
      ^kill --signal $signal ...($procs | get pid)
    }
  }

  export def "widget grep" [] {
    grep_base 'Text' $"rg --no-heading --line-number '' ($dir_placeholder)"
  }

  def grep_base [name: string, grep_command: string] {
    let grep_command = $grep_command | str replace $dir_placeholder '.'

    # Custom actions can only be defined in file-based channels
    let cable_dir = (mktemp --directory)
    {
      metadata: {name: text}
      source: {command: $grep_command, ansi: true, output: '{strip_ansi|split:\::0}'}
      preview: {
        command: 'bat --number --color=always {strip_ansi|split:\::0|replace:s/\\/\\/g|replace:s/"/\"/g|replace:s/^|$/"/g} --highlight-line {strip_ansi|split:\::1}'
        offset: '{strip_ansi|split:\::1}'
      }
      ui: {
        input_bar: {header: $name}
        preview_panel: {header: '{strip_ansi|split:\::..2}', word_wrap: true}
      }
      keybindings: {'alt-e': 'actions:edit'}
      actions: {
        edit: {
          description: 'Open in editor'
          mode: fork
          command: 'nvim +{strip_ansi|split:\::1} {strip_ansi|split:\::0}'
        }
      }
    }
    | to toml
    | save ([$cable_dir 'text.toml'] | path join)

    tv --cable-dir $cable_dir text
    | lines
    | each { to nuon }
    | str join " "
    | commandline edit --insert $in
  }
}

use bigolu-widgets *
