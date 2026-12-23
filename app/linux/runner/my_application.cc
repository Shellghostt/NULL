#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  FlMethodChannel* security_channel;
  GDBusConnection* session_bus;
  GDBusConnection* system_bus;
  guint screen_signals[3];
  guint sleep_signal;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static gboolean name_has_owner(GDBusConnection* bus, const gchar* name) {
  if (bus == nullptr) return FALSE;
  g_autoptr(GError) error = nullptr;
  g_autoptr(GVariant) response = g_dbus_connection_call_sync(
      bus, "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
      "NameHasOwner", g_variant_new("(s)", name), G_VARIANT_TYPE("(b)"),
      G_DBUS_CALL_FLAGS_NONE, 1000, nullptr, &error);
  if (response == nullptr) return FALSE;
  gboolean owned = FALSE;
  g_variant_get(response, "(b)", &owned);
  return owned;
}

static void lock_signal_cb(GDBusConnection*, const gchar*, const gchar*,
                           const gchar*, const gchar*, GVariant* parameters,
                           gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (!g_variant_is_of_type(parameters, G_VARIANT_TYPE("(b)"))) return;
  gboolean active = FALSE;
  g_variant_get(parameters, "(b)", &active);
  if (active && self->security_channel != nullptr) {
    fl_method_channel_invoke_method(self->security_channel, "lock", nullptr,
                                   nullptr, nullptr, nullptr);
  }
}

static void security_method_cb(FlMethodChannel*, FlMethodCall* call, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (g_strcmp0(fl_method_call_get_name(call), "getPrivacyStatus") != 0) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  const gboolean lock_available =
      name_has_owner(self->session_bus, "org.freedesktop.ScreenSaver") ||
      name_has_owner(self->session_bus, "org.gnome.ScreenSaver") ||
      name_has_owner(self->session_bus, "org.xfce.ScreenSaver");
  g_autoptr(FlValue) value = fl_value_new_map();
  fl_value_set_string_take(value, "sessionLockNotifications", fl_value_new_bool(lock_available));
  fl_value_set_string_take(value, "suspendNotifications",
      fl_value_new_bool(name_has_owner(self->system_bus, "org.freedesktop.login1")));
  g_autoptr(FlMethodResponse) response = FL_METHOD_RESPONSE(fl_method_success_response_new(value));
  fl_method_call_respond(call, response, nullptr);
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_default_size(window, 1280, 720);

  // If you want to use a header bar, uncomment the following lines.
  // Header bars are commonly used in GNOME based desktop environments and
  // allow additional widgets to be added to the title bar.
  // See https://docs.gtk.org/gtk3/class.HeaderBar.html
  // GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
  // gtk_widget_show(GTK_WIDGET(header_bar));
  // gtk_header_bar_set_show_close_button(header_bar, TRUE);
  // gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));

  gtk_window_set_title(window, "NULL");

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->security_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "null/vault_security", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->security_channel, security_method_cb, self, nullptr);
  self->session_bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  self->system_bus = g_bus_get_sync(G_BUS_TYPE_SYSTEM, nullptr, nullptr);
  if (self->session_bus != nullptr) {
    const gchar* services[] = {"org.freedesktop.ScreenSaver", "org.gnome.ScreenSaver", "org.xfce.ScreenSaver"};
    const gchar* paths[] = {"/org/freedesktop/ScreenSaver", "/org/gnome/ScreenSaver", "/org/xfce/ScreenSaver"};
    for (guint i = 0; i < 3; ++i) {
      self->screen_signals[i] = g_dbus_connection_signal_subscribe(
          self->session_bus, services[i], services[i], "ActiveChanged", paths[i],
          nullptr, G_DBUS_SIGNAL_FLAGS_NONE, lock_signal_cb, self, nullptr);
    }
  }
  if (self->system_bus != nullptr) {
    self->sleep_signal = g_dbus_connection_signal_subscribe(
        self->system_bus, "org.freedesktop.login1", "org.freedesktop.login1.Manager",
        "PrepareForSleep", "/org/freedesktop/login1", nullptr,
        G_DBUS_SIGNAL_FLAGS_NONE, lock_signal_cb, self, nullptr);
  }

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  if (self->session_bus != nullptr) {
    for (guint id : self->screen_signals) {
      if (id != 0) g_dbus_connection_signal_unsubscribe(self->session_bus, id);
    }
  }
  if (self->system_bus != nullptr && self->sleep_signal != 0) {
    g_dbus_connection_signal_unsubscribe(self->system_bus, self->sleep_signal);
    self->sleep_signal = 0;
  }
  g_clear_object(&self->session_bus);
  g_clear_object(&self->system_bus);
  g_clear_object(&self->security_channel);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
