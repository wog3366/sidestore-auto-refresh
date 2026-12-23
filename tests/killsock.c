// killsock <pid>: does to the sockets of a process what iOS does to those of a suspended app. The
// descriptors stay open, but every call on them fails (Apple's Technical Note TN2277).
#include <stdio.h>
#include <stdlib.h>

int pid_shutdown_sockets(int pid, int level);

int main(int argc, char **argv) {
    const int disconnect_all = 2; // SHUTDOWN_SOCKET_LEVEL_DISCONNECT_ALL
    if (argc != 2 || pid_shutdown_sockets(atoi(argv[1]), disconnect_all) != 0) {
        perror("pid_shutdown_sockets");
        return 1;
    }
    return 0;
}
