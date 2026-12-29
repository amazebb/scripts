/* Loaded into the program by xcprof: hold it before main() until xctrace records it */
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

__attribute__((constructor)) static void gate(void)
{
	const char *dir = getenv("XCPROF_DIR");
	char path[1024];
	FILE *f;

	if (!dir)
		return;

	snprintf(path, sizeof(path), "%s/pid", dir);
	f = fopen(path, "w");
	snprintf(path, sizeof(path), "%s/go", dir);
	/* programs it starts run freely */
	unsetenv("XCPROF_DIR");
	unsetenv("DYLD_INSERT_LIBRARIES");
	if (!f)
		return;
	fprintf(f, "%d\n", (int)getpid());
	fclose(f);

	fputs("xcprof: waiting for xctrace to start\n", stderr);
	for (int i = 0; i < 1200 && access(path, F_OK); ++i)
		usleep(50000);
}
