/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

// One paired computer: how to reach it, what sudo does there, and Unpair.
public class Pairing.DetailView : Gtk.Box {
    public Backend backend { get; construct; }
    public PairInfo pair { get; construct; }

    public signal void back ();
    public signal void unpaired ();

    private Gtk.Label sudo_label;
    private Gtk.Label desktop_error;
    private Gtk.Box apps_box;

    public DetailView (Backend backend, PairInfo pair) {
        Object (backend: backend, pair: pair);
    }

    construct {
        orientation = VERTICAL;
        spacing = 12;
        margin_top = 12;
        margin_bottom = 12;
        margin_start = 12;
        margin_end = 12;

        var back_button = new Gtk.Button.with_label (_("Paired Computers")) {
            halign = START
        };
        back_button.add_css_class ("flat");
        back_button.clicked.connect (() => back ());

        var title = new Gtk.Label (pair.peer_name) {
            halign = START,
            xalign = 0
        };
        title.add_css_class (Granite.STYLE_CLASS_H1_LABEL);
        var status = new Gtk.Label (pair.online ? _("On") : _("Not on right now")) {
            halign = START,
            xalign = 0
        };
        status.add_css_class (Granite.CssClass.DIM);

        var grid = new Gtk.Grid () {
            row_spacing = 12,
            column_spacing = 12
        };
        add_row (grid, 0, _("Account there"), pair.peer_account);
        var ssh = new Gtk.Label ("ssh %s".printf (pair.alias)) {
            halign = START,
            xalign = 0,
            selectable = true
        };
        ssh.add_css_class ("monospace");
        add_widget (grid, 1, _("Connect from Terminal"), ssh);
        sudo_label = new Gtk.Label (_("Checking…")) {
            halign = START,
            xalign = 0,
            wrap = true,
            max_width_chars = 50
        };
        add_widget (grid, 2, _("sudo there"), sudo_label);

        var note = new Gtk.Label (_("Pairing never changes who may use sudo. What you see is how %s is set up right now.").printf (pair.peer_name)) {
            halign = START,
            xalign = 0,
            wrap = true,
            max_width_chars = 60
        };
        note.add_css_class (Granite.CssClass.DIM);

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
            halign = START,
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
        var allow_row = new Gtk.Box (HORIZONTAL, 12);
        var allow_text = new Gtk.Label (_("Allow Open Desktop from %s").printf (pair.peer_name)) {
            halign = START,
            xalign = 0,
            hexpand = true
        };
        allow_row.append (allow_text);
        allow_row.append (allow);

        var unpair = new Gtk.Button.with_label (_("Unpair…")) {
            halign = START,
            margin_top = 12
        };
        unpair.add_css_class (Granite.CssClass.DESTRUCTIVE);
        unpair.clicked.connect (confirm_unpair);

        append (back_button);
        append (title);
        append (status);
        append (grid);
        append (note);
        append (open_button);
        append (desktop_error);
        append (allow_row);
        apps_box = new Gtk.Box (VERTICAL, 6);
        append (apps_box);
        append (unpair);
        load_sudo.begin ();
        load_apps.begin ();
    }

    private static void add_row (Gtk.Grid grid, int row, string label, string value) {
        add_widget (grid, row, label, new Gtk.Label (value) {
            halign = START,
            xalign = 0,
            selectable = true
        });
    }

    private static void add_widget (Gtk.Grid grid, int row, string label, Gtk.Widget widget) {
        var name = new Gtk.Label (label) {
            halign = END,
            xalign = 1,
            valign = START
        };
        name.add_css_class (Granite.CssClass.DIM);
        grid.attach (name, 0, row);
        grid.attach (widget, 1, row);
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
            var heading = new Gtk.Label (_("Apps that may use %s").printf (pair.peer_name)) {
                halign = START,
                xalign = 0,
                margin_top = 6
            };
            heading.add_css_class (Granite.STYLE_CLASS_H4_LABEL);
            apps_box.append (heading);
            foreach (var app in apps) {
                var row = new Gtk.Box (HORIZONTAL, 12);
                row.append (new Gtk.Label (app.app) {
                    halign = START,
                    xalign = 0,
                    hexpand = true
                });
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
                row.append (toggle);
                apps_box.append (row);
            }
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
