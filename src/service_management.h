#ifndef SERVICE_MANAGEMENT_H
#define SERVICE_MANAGEMENT_H

#include <gio/gio.h>
#include <glib.h>

typedef void (*service_job_completed_cb)(const char *result, gpointer user_data);

typedef struct {
  char *expected_status;
  service_job_completed_cb callback;
  gpointer user_data;
  GFileMonitor *monitor;
  gulong handler_id;
  // TRUE when the last status reported by the service says it is not running
  gboolean stopped;
} ServiceManagementContext;

void service_management_context_destroy(ServiceManagementContext *ctx);

unsigned int set_service_status(ServiceManagementContext *ctx, char *expected_status, char *command,
                                GError **error);

/**
 * Request stop of the service.
 *
 * Returns 0 when the stop was requested and its completion will be reported
 * through the subscribed callback, 1 when the service is already stopped and
 * there is nothing to wait for, and -1 on error.
 */
int stop_service(ServiceManagementContext *ctx, GError **error);

int service_management_subscribe_job_removed(ServiceManagementContext *ctx,
                                             service_job_completed_cb callback, gpointer user_data);

#endif /* SERVICE_MANAGEMENT_H */
