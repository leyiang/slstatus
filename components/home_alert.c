/* See LICENSE file for copyright and license details. */
#include <stdio.h>
#include <string.h>
#include <time.h>

#include "../slstatus.h"
#include "../util.h"

#define ARG_SEP '|'
#define CACHE_SECONDS 10
#define DEFAULT_WARNING "close tailscale at home"

static int
parse_args(const char *arg, char *interface, size_t interface_size,
           char *home_essid, size_t home_essid_size, const char **message)
{
	const char *sep1, *sep2;
	size_t len;

	if (!arg || !(sep1 = strchr(arg, ARG_SEP)))
		return 0;
	if (sep1 == arg || !sep1[1])
		return 0;

	len = sep1 - arg;
	if (len >= interface_size)
		return 0;
	memcpy(interface, arg, len);
	interface[len] = '\0';

	sep2 = strchr(sep1 + 1, ARG_SEP);
	if (sep2) {
		len = sep2 - (sep1 + 1);
		if (len == 0 || len >= home_essid_size)
			return 0;
		memcpy(home_essid, sep1 + 1, len);
		home_essid[len] = '\0';
		*message = sep2[1] ? sep2 + 1 : DEFAULT_WARNING;
	} else {
		len = strlen(sep1 + 1);
		if (len == 0 || len >= home_essid_size)
			return 0;
		memcpy(home_essid, sep1 + 1, len + 1);
		*message = DEFAULT_WARNING;
	}

	return 1;
}

static int
tailscale_backend_running(void)
{
	FILE *fp;
	char line[512];
	int running;

	if (!(fp = popen("tailscale status --json 2>/dev/null", "r"))) {
		warn("popen 'tailscale status --json':");
		return 0;
	}

	running = 0;
	while (fgets(line, sizeof(line), fp)) {
		if (!strstr(line, "\"BackendState\""))
			continue;
		if (strstr(line, "\"Stopped\"") || strstr(line, "\"NoState\"")) {
			running = 0;
			break;
		}
		running = 1;
		break;
	}

	if (pclose(fp) < 0) {
		warn("pclose 'tailscale status --json':");
		return 0;
	}

	return running;
}

const char *
home_alert(const char *arg)
{
	static char status[128];
	static char last_arg[256];
	static time_t last_check;
	static int last_running;
	char interface[64], home_essid[128];
	const char *current_essid, *message;
	time_t now;

	if (!parse_args(arg, interface, sizeof(interface), home_essid,
	                sizeof(home_essid), &message))
		return NULL;

	current_essid = wifi_essid(interface);
	if (!current_essid || strcmp(current_essid, home_essid) != 0)
		return NULL;

	now = time(NULL);
	if (strcmp(last_arg, arg) != 0 || last_check == 0 ||
	    now == (time_t)-1 || difftime(now, last_check) >= CACHE_SECONDS) {
		last_running = tailscale_backend_running();
		if (esnprintf(last_arg, sizeof(last_arg), "%s", arg) < 0)
			return NULL;
		last_check = now;
	}

	if (!last_running)
		return NULL;

	if (esnprintf(status, sizeof(status), "%s", message) < 0)
		return NULL;

	return status;
}
