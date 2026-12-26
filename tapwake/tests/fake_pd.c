// SPDX-License-Identifier: MIT
/* A stand-in for PowerDevil: counts the calls of wakeup in a file */
#include <stdio.h>
#include <stdlib.h>
#include <systemd/sd-bus.h>

static const char *out;

static int wakeup(sd_bus_message *m, void *data, sd_bus_error *err)
{
	FILE *f = fopen(out, "a");

	(void)data; (void)err;
	fputs("wakeup\n", f);
	fclose(f);
	return sd_bus_reply_method_return(m, NULL);
}

static const sd_bus_vtable with_wakeup[] = {
	SD_BUS_VTABLE_START(0),
	SD_BUS_METHOD("wakeup", NULL, NULL, wakeup, SD_BUS_VTABLE_UNPRIVILEGED),
	SD_BUS_VTABLE_END
};

static const sd_bus_vtable without[] = {
	SD_BUS_VTABLE_START(0),
	SD_BUS_METHOD("refreshStatus", NULL, NULL, wakeup, SD_BUS_VTABLE_UNPRIVILEGED),
	SD_BUS_VTABLE_END
};

int main(int argc, char **argv)
{
	sd_bus *bus;

	out = argv[1];
	if (sd_bus_default_user(&bus) < 0 ||
	    sd_bus_add_object_vtable(bus, NULL, "/org/kde/Solid/PowerManagement",
				     "org.kde.Solid.PowerManagement",
				     argc > 2 ? without : with_wakeup, NULL) < 0 ||
	    sd_bus_request_name(bus, "org.kde.Solid.PowerManagement", 0) < 0)
		return 1;
	puts("ready"); fflush(stdout);
	for (;;) {
		if (sd_bus_process(bus, NULL) > 0)
			continue;
		if (sd_bus_wait(bus, (uint64_t)-1) < 0)
			return 1;
	}
}
