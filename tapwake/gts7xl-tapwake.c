// SPDX-License-Identifier: MIT
/*
 * Double tap on the dark screen of the Galaxy Tab S7+ lights it.
 *
 * The kernel's touch driver reports the double tap as KEY_WAKEUP on an input
 * device of its own. KWin leaves that key alone on purpose, so this asks
 * PowerDevil for the screen, the same way a key press would.
 *
 * It needs nothing but the C library, so the kernel's build script can make
 * it with the kernel's compiler. busctl of systemd talks to the session bus.
 */
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <linux/input.h>
#include <spawn.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#define DEVICE_NAME	"STM FTS Double Tap"
#define PM_SERVICE	"org.kde.Solid.PowerManagement"
#define PM_PATH		"/org/kde/Solid/PowerManagement"
#define BUSCTL		"busctl"

extern char **environ;

#define say(...) (fprintf(stderr, __VA_ARGS__), fputc('\n', stderr))

/* For the tests: another root than / */
static const char *root(void)
{
	const char *r = getenv("TAPWAKE_ROOT");

	return r ? r : "";
}

static bool read_line(const char *path, char *line, size_t len)
{
	FILE *f = fopen(path, "re");

	line[0] = 0;
	if (!f)
		return false;
	if (fgets(line, len, f))
		line[strcspn(line, "\n")] = 0;
	fclose(f);
	return true;
}

/* The event node of the double tap device: its name ("event5"), or -ENODEV */
static int find_event(char *event, size_t len)
{
	char path[PATH_MAX], line[80];
	struct dirent *d;
	int ret = -ENODEV;
	DIR *dir;

	snprintf(path, sizeof(path), "%s/sys/class/input", root());
	dir = opendir(path);
	if (!dir)
		return -errno;
	while (ret && (d = readdir(dir))) {
		if (strncmp(d->d_name, "event", 5))
			continue;
		snprintf(path, sizeof(path), "%s/sys/class/input/%s/device/name",
			 root(), d->d_name);
		if (read_line(path, line, sizeof(line)) && !strcmp(line, DEVICE_NAME)) {
			snprintf(event, len, "%s", d->d_name);
			ret = 0;
		}
	}
	closedir(dir);
	return ret;
}

/* An open file, or -errno: -ENODEV when it is not there, -EACCES when not allowed */
static int open_device(void)
{
	char event[NAME_MAX + 1], path[PATH_MAX];
	int fd, ret = find_event(event, sizeof(event));

	if (ret)
		return ret;
	snprintf(path, sizeof(path), "%s/dev/input/%s", root(), event);
	fd = open(path, O_RDONLY | O_CLOEXEC);
	return fd < 0 ? -errno : fd;
}

/* Runs busctl and waits for it. 0 when it worked */
static int light_screen(void)
{
	char *const argv[] = { BUSCTL, "--user", "--quiet", "--timeout=5", "call",
			       PM_SERVICE, PM_PATH, PM_SERVICE, "wakeup", NULL };
	int status, ret;
	pid_t pid;

	ret = posix_spawnp(&pid, BUSCTL, NULL, NULL, argv, environ);
	if (ret) {
		say("cannot start busctl: %s", strerror(ret));
		return -ret;
	}
	while (waitpid(pid, &status, 0) < 0)
		if (errno != EINTR)
			return -errno;
	if (WIFEXITED(status) && !WEXITSTATUS(status))
		return 0;
	/* busctl has said why */
	say("PowerDevil did not light the screen");
	return -EIO;
}

/* Until the device goes away. Returns the reason as -errno */
static int watch_device(int fd)
{
	struct input_event ev;
	unsigned long taps = 0;
	ssize_t n;

	for (;;) {
		n = read(fd, &ev, sizeof(ev));
		if (n < 0 && errno == EINTR)
			continue;
		if (n != sizeof(ev))
			return n < 0 ? -errno : -EIO;
		if (ev.type != EV_KEY || ev.code != KEY_WAKEUP || ev.value != 1)
			continue;
		taps++;
		if (!light_screen())
			say("double tap %lu: screen on", taps);
	}
}

static _Noreturn void watch(void)
{
	int fd, why = 0, ret;

	for (;;) {
		fd = open_device();
		if (fd >= 0) {
			say("waiting for double taps");
			why = 0;
			ret = watch_device(fd);
			close(fd);
			say("the double tap device went away (%s), looking for it again",
			    strerror(-ret));
		} else if (fd != why) {
			/* Say it once, not every few seconds */
			why = fd;
			if (fd == -ENODEV)
				say("no \"%s\" input device: this kernel has no double tap", DEVICE_NAME);
			else if (fd == -EACCES)
				say("may not read the double tap device yet (waiting for the login session)");
			else
				say("cannot open the double tap device: %s", strerror(-fd));
		}
		sleep(fd == -ENODEV ? 30 : 3);
	}
}

/* The I2C device above the input device holds the switch and counts the taps */
static bool device_attr(const char *event, const char *attr, char *line, size_t len)
{
	char path[PATH_MAX];

	snprintf(path, sizeof(path), "%s/sys/class/input/%s/device/device/%s",
		 root(), event, attr);
	return read_line(path, line, len);
}

/* PowerDevil is on the session bus and knows the method */
static bool powerdevil_ready(void)
{
	char line[300];
	bool found = false;
	FILE *p;

	p = popen(BUSCTL " --user --no-pager --timeout=5 introspect " PM_SERVICE " "
		  PM_PATH " " PM_SERVICE " 2>&1", "re");
	if (!p)
		return false;
	while (fgets(line, sizeof(line), p))
		if (!strncmp(line, ".wakeup ", 8))
			found = true;
	return pclose(p) == 0 && found;
}

static int check(void)
{
	char event[NAME_MAX + 1], line[80];
	bool good = true;
	int fd, ret;

	ret = find_event(event, sizeof(event));
	if (ret) {
		puts("NO  kernel: no \"" DEVICE_NAME "\" device, this kernel has no double tap");
		puts("TAPWAKE-NOT-READY");
		return 1;
	}
	printf("OK  kernel: double tap device is %s\n", event);

	if (device_attr(event, "power/wakeup", line, sizeof(line)) && !strcmp(line, "enabled")) {
		puts("OK  switch: double tap is on");
	} else {
		printf("NO  switch: double tap is off (power/wakeup says \"%s\")\n", line);
		good = false;
	}
	if (device_attr(event, "power/wakeup_active_count", line, sizeof(line)) && line[0])
		printf("    touch wakeups the kernel has seen since the start: %s\n", line);

	fd = open_device();
	if (fd >= 0) {
		close(fd);
		puts("OK  access: this user may read the device");
	} else {
		printf("NO  access: %s\n", strerror(-fd));
		good = false;
	}

	if (powerdevil_ready()) {
		puts("OK  PowerDevil: can light the screen");
	} else {
		puts("NO  PowerDevil: not on the session bus, or it has no wakeup method");
		good = false;
	}

	puts(good ? "TAPWAKE-OK" : "TAPWAKE-NOT-READY");
	return !good;
}

int main(int argc, char **argv)
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	if (argc == 2 && !strcmp(argv[1], "watch"))
		watch();
	if (argc == 2 && !strcmp(argv[1], "check"))
		return check();
	say("usage: gts7xl-tapwake watch | check");
	return 2;
}
