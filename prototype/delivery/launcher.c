// PROTOTYPE: throwaway. The app bundle's executable stays the same across
// rebuilds, so the Accessibility grant survives while harness.swift changes.
// The harness is a child of this app, so it uses this app's permissions.
#include <libgen.h>
#include <mach-o/dyld.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>

extern char **environ;

int main(void) {
    char exe[4096];
    uint32_t size = sizeof(exe);
    if (_NSGetExecutablePath(exe, &size) != 0) return 1;
    // <build dir>/AppCapProto.app/Contents/MacOS/AppCapProto -> <build dir>
    char *dir = exe;
    for (int i = 0; i < 4; i++) dir = dirname(dir);
    char harness[4200], run[4200];
    snprintf(harness, sizeof(harness), "%s/harness", dir);
    snprintf(run, sizeof(run), "%s/run", dir);
    char *argv[] = {harness, run, NULL};
    pid_t pid;
    if (posix_spawn(&pid, harness, NULL, NULL, argv, environ) != 0) return 1;
    int status;
    waitpid(pid, &status, 0);
    return 0;
}
