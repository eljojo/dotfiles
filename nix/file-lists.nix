{ pkgs, ... }:

# Every night this Mac lists its files and sends the list to nelly and bart, for the Files
# pages of lab.eljojo.net. What is listed, and how, is all in the lisa repository, which
# this only knows by where it is checked out.
let
  script = "/Users/jojo/code/lisa/scripts/mac-file-lists";

  # macOS gives Full Disk Access to one program, by what it is made of, and Nix makes a new
  # one with every update. So this is copied once, to a place that stays. It starts the
  # script and waits: if it became the script, macOS would ask about that instead.
  launcher = pkgs.runCommandCC "file-lists-launcher" { } ''
    cat > main.c <<'C'
    #include <spawn.h>
    #include <stdio.h>
    #include <string.h>
    #include <sys/wait.h>
    extern char **environ;
    int main(void) {
      char *args[] = {"${script}", NULL};
      pid_t child;
      int status, failed = posix_spawn(&child, args[0], NULL, NULL, args, environ);
      if (failed) {
        fprintf(stderr, "%s: %s\n", args[0], strerror(failed));
        return 1;
      }
      if (waitpid(child, &status, 0) < 0) return 1;
      return WIFEXITED(status) ? WEXITSTATUS(status) : 1;
    }
    C
    mkdir -p $out/bin
    $CC -O2 -o $out/bin/file-lists main.c
  '';
  installed = "/usr/local/libexec/file-lists";
in
{
  # Not replaced when it is there: macOS would forget what it was allowed.
  # GOTCHA: not postActivation, which comes after the jobs are loaded. A job whose
  # program is missing when it is loaded ends with 78 (EX_CONFIG), and launchd doesn't
  # start it again until it is unloaded.
  system.activationScripts.extraActivation.text = ''
    if [ ! -e ${installed} ]; then
      mkdir -p ${dirOf installed}
      install -m 755 -o root -g wheel ${launcher}/bin/file-lists ${installed}
      echo "file-lists: turn on Full Disk Access for ${installed}, in System Settings, Privacy & Security" >&2
    fi
  '';

  launchd.user.agents.file-lists = {
    path = [
      pkgs.nix
      pkgs.python3
      pkgs.rsync
      "/usr/bin:/bin:/usr/sbin:/sbin"
    ];
    serviceConfig = {
      ProgramArguments = [ installed ];
      # When it wakes up, if it was asleep. At login too, for a night it was off: a day
      # that has its list is left alone.
      StartCalendarInterval = [
        {
          Hour = 1;
          Minute = 0;
        }
      ];
      RunAtLoad = true;
      ProcessType = "Background";
      LowPriorityIO = true;
      StandardOutPath = "/Users/jojo/Library/Logs/file-lists.log";
      StandardErrorPath = "/Users/jojo/Library/Logs/file-lists.log";
    };
  };
}
