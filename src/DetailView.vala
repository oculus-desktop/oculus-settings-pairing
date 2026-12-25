/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

// One paired computer: how to reach it, what sudo does there, and Unpair.
public class Pairing.DetailView : Switchboard.SettingsPage {
    public Backend backend { get; construct; }
    public PairInfo pair { get; construct; }

    public signal void unpaired ();

    private Gtk.Label sudo_label;
    private Gtk.Label desktop_error;
    private Gtk.Box apps_box;

    public DetailView (Backend backend, PairInfo pair) {
        Object (
            backend: backend,
            pair: pair,
            title: pair.peer_name,
            icon: new ThemedIcon ("com.oculusdesktop.settings.pairing.computer"),
            description: "%s\n%s".printf (
                pair.online ? _("On") : _("Not on right now"),
                _("Choose what this computer and %s may do with each other.").printf (pair.peer_name)
            )
        );
    }

    construct {
        var connection_list = card_list ();
        connection_list.append (info_row (_("Account there"), value_label (pair.peer_account)));
        var ssh = value_label ("ssh %s".printf (pair.alias));
        ssh.add_css_class ("monospace");
        connection_list.append (info_row (_("Connect from Terminal"), ssh));
        sudo_label = value_label (_("Checking…"));
        sudo_label.selectable = false;
        connection_list.append (info_row (_("sudo there"), sudo_label));

        var connection = new Gtk.Box (VERTICAL, 6);
        connection.append (new Granite.HeaderLabel (_("Connection")) {
            mnemonic_widget = connection_list,
            secondary_text = _("Pairing never changes who may use sudo. What you see is how %s is set up right now.").printf (pair.peer_name)
        });
        connection.append (connection_list);

        var open_button = new Gtk.Button.with_label (_("Open Desktop")) {
            halign = START,
            sensitive = pair.online
        };
        open_button.add_css_class (Granite.CssClass.SUGGESTED);
        open_button.clicked.connect (() => open_desktop.begin (open_button));
        desktop_error = new Gtk.Label ("") {
            halign = START,
            xalign = 0,
            wrap = true,
            max_width_chars = 60,
            visible = false
        };
        desktop_error.add_css_class (Granite.CssClass.ERROR);
        var allow = new Gtk.Switch () {
            active = pair.allow_desktop,
            valign = CENTER
        };
        allow.notify["active"].connect (() => {
            backend.set_allow_desktop.begin (pair.id, allow.active, (obj, res) => {
                try {
                    backend.set_allow_desktop.end (res);
                } catch (GLib.Error e) {
                    warning ("%s", e.message);
                }
            });
        });
        var allow_list = card_list ();
        allow_list.append (switch_row (_("Allow Open Desktop from %s").printf (pair.peer_name), allow));

        var desktop = new Gtk.Box (VERTICAL, 6);
        desktop.append (new Granite.HeaderLabel (_("Desktop")));
        desktop.append (allow_list);
        desktop.append (open_button);
        desktop.append (desktop_error);

        apps_box = new Gtk.Box (VERTICAL, 6) {
            visible = false
        };

        var box = new Gtk.Box (VERTICAL, 24);
        box.append (connection);
        box.append (desktop);
        box.append (apps_box);
        child = box;

        var unpair = add_button (_("Unpair…"));
        unpair.add_css_class (Granite.CssClass.DESTRUCTIVE);
        unpair.clicked.connect (confirm_unpair);

        load_sudo.begin ();
        load_apps.begin ();
    }

    private static Gtk.ListBox card_list () {
        var list = new Gtk.ListBox () {
            overflow = HIDDEN,
            selection_mode = NONE
        };
        list.add_css_class (Granite.STYLE_CLASS_RICH_LIST);
        list.add_css_class (Granite.STYLE_CLASS_CARD);
        list.add_css_class (Granite.STYLE_CLASS_ROUNDED);
        return list;
    }

    private static Gtk.Label value_label (string value) {
        var label = new Gtk.Label (value) {
            halign = START,
            xalign = 0,
            wrap = true,
            max_width_chars = 50,
            selectable = true
        };
        label.add_css_class (Granite.CssClass.DIM);
        return label;
    }

    private static Gtk.ListBoxRow info_row (string name, Gtk.Label value) {
        var box = new Gtk.Box (VERTICAL, 2);
        box.append (new Gtk.Label (name) {
            halign = START,
            xalign = 0
        });
        box.append (value);
        return new Gtk.ListBoxRow () {
            child = box,
            activatable = false
        };
    }

    private static Gtk.ListBoxRow switch_row (string name, Gtk.Switch toggle) {
        var box = new Gtk.Box (HORIZONTAL, 12);
        box.append (new Gtk.Label (name) {
            halign = START,
            xalign = 0,
            hexpand = true,
            wrap = true,
            mnemonic_widget = toggle
        });
        box.append (toggle);
        return new Gtk.ListBoxRow () {
            child = box,
            activatable = false
        };
    }

    private async void load_sudo () {
        if (!pair.online) {
            sudo_label.label = _("Not known while %s is off").printf (pair.peer_name);
            return;
        }
        try {
            switch (yield backend.get_peer_sudo (pair.id)) {
                case "passwordless":
                    sudo_label.label = _("Works without a password, because %s already allows that for %s").printf (pair.peer_name, pair.peer_account);
                    break;
                case "password":
                    sudo_label.label = _("Asks for %s's password there").printf (pair.peer_account);
                    break;
                default:
                    sudo_label.label = _("%s can't use sudo on %s").printf (pair.peer_account, pair.peer_name);
                    break;
            }
        } catch (GLib.Error e) {
            sudo_label.label = e.message;
        }
    }

    /* Asks the other computer to share its desktop for this one connection and opens a viewer on it. Nothing is asked
     * of either person: the pairing is the permission, and the person there is told while it is in use. */
    private async void open_desktop (Gtk.Button button) {
        desktop_error.visible = false;
        button.sensitive = false;
        try {
            var answer = yield backend.open_desktop (pair.id);
            yield RemoteScreen.open (answer, pair.peer_name, () => {
                desktop_error.label = _("The desktop could not be opened.");
                desktop_error.visible = true;
            });
        } catch (GLib.Error e) {
            desktop_error.label = e.message;
            desktop_error.visible = true;
        }
        button.sensitive = pair.online;
    }

    /* Apps that have asked to use this computer, each with a switch. Flatpak apps are not let in until switched on. */
    private async void load_apps () {
        try {
            var apps = yield backend.get_apps (pair.id);
            if (apps.size == 0) {
                return;
            }
            var apps_list = card_list ();
            foreach (var app in apps) {
                var toggle = new Gtk.Switch () {
                    active = app.allowed,
                    valign = CENTER
                };
                var name = app.app;
                toggle.notify["active"].connect (() => {
                    backend.set_app.begin (pair.id, name, toggle.active, (obj, res) => {
                        try {
                            backend.set_app.end (res);
                        } catch (GLib.Error e) {
                            warning ("%s", e.message);
                        }
                    });
                });
                apps_list.append (switch_row (app.app, toggle));
            }
            apps_box.append (new Granite.HeaderLabel (_("Apps that may use %s").printf (pair.peer_name)) {
                mnemonic_widget = apps_list
            });
            apps_box.append (apps_list);
            apps_box.visible = true;
        } catch (GLib.Error e) {
            // The session service is not running: nothing has asked
            debug ("%s", e.message);
        }
    }

    private void confirm_unpair () {
        var dialog = new Granite.MessageDialog.with_image_from_icon_name (
            _("Unpair from %s?").printf (pair.peer_name),
            _("The keys are removed from this computer now. If %s is off, it is told as soon as it is on again.").printf (pair.peer_name),
            "dialog-question",
            Gtk.ButtonsType.NONE
        ) {
            transient_for = (Gtk.Window) get_root (),
            modal = true
        };
        dialog.add_button (_("Cancel"), Gtk.ResponseType.CANCEL);
        var button = (Gtk.Button) dialog.add_button (_("Unpair"), Gtk.ResponseType.ACCEPT);
        button.add_css_class (Granite.CssClass.DESTRUCTIVE);
        dialog.response.connect ((id) => {
            dialog.destroy ();
            if (id == Gtk.ResponseType.ACCEPT) {
                backend.unpair.begin (pair.id, (obj, res) => {
                    try {
                        backend.unpair.end (res);
                    } catch (GLib.Error e) {
                        warning ("%s", e.message);
                    }
                    unpaired ();
                });
            }
        });
        dialog.present ();
    }
}
