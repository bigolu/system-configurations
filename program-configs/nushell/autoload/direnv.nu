$env.config.hooks.pre_prompt ++= [
  {
    if (which direnv | is-empty) {
      return
    }

    direnv export json e> /dev/stderr
    # This is needed if direnv exits with a non-zero exit code, for example when
    # the .envrc is blocked.
    | (complete).stdout
    | from json
    | default {}
    | do --env {
      $in
      | record where value == null
      | columns
      | hide-env ...$in

      $in
      | record where value != null
      | load-env
    }
  }
]
