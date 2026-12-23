/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

// On the computer that is asked: who wants to pair, and the number that computer shows.
public class Pairing.RequestDialog : Granite.Dialog {
    public Backend backend { get; construct; }
    public RequestInfo request { get; construct; }

    private Gtk.Entry entry;
    private Gtk.Label error_label;
    private Gtk.Button accept_button;

    public RequestDialog (Gtk.Window? parent, Backend backend, RequestInfo request) {
        Object (transient_for: parent, modal: true, backend: backend, request: request,
                title: _("Pair with %s").printf (request.peer_name));
    }

    construct {
        default_width = 460;
        var heading = new Gtk.Label (_("%s wants to pair with your account").printf (request.peer_name)) {
            halign = START,
            xalign = 0,
            wrap = true
        };
        heading.add_css_class (Granite.STYLE_CLASS_H3_LABEL);
        var detail = new Gtk.Label (_("It asks for the account “%s” on %s. Pairing lets the two sign in to each other over SSH without a password, and lets apps use each other's computer. Only continue if you started this.")
                                    .printf (request.peer_account, request.peer_name)) {
            halign = START,
            xalign = 0,
            wrap = true,
            max_width_chars = 44
        };
        entry = new Gtk.Entry () {
            placeholder_text = _("Number shown on %s").printf (request.peer_name),
            max_length = 7,
            input_purpose = DIGITS,
            activates_default = true
        };
        entry.add_css_class ("numeric");
        entry.changed.connect (() => accept_button.sensitive = digits ().length == 6);
        error_label = new Gtk.Label ("") {
            halign = START,
            xalign = 0,
            wrap = true,
            visible = false
        };
        error_label.add_css_class (Granite.CssClass.ERROR);

        var content = get_content_area () as Gtk.Box;
        var body = new Gtk.Box (VERTICAL, 12) {
            margin_top = 12,
            margin_bottom = 12,
            margin_start = 18,
            margin_end = 18
        };
        body.append (heading);
        body.append (detail);
        body.append (entry);
        body.append (error_label);
        content.append (body);

        add_button (_("Decline"), Gtk.ResponseType.CANCEL);
        accept_button = (Gtk.Button) add_button (_("Pair"), Gtk.ResponseType.ACCEPT);
        accept_button.add_css_class (Granite.CssClass.SUGGESTED);
        accept_button.sensitive = false;
        set_default_response (Gtk.ResponseType.ACCEPT);
        response.connect (on_response);
    }

    private string digits () {
        return entry.text.replace (" ", "");
    }

    private void on_response (int id) {
        if (id == Gtk.ResponseType.ACCEPT) {
            accept_button.sensitive = false;
            accept.begin ();
            return;
        }
        backend.decline.begin (request.link);
        destroy ();
    }

    private async void accept () {
        try {
            // The person's password is asked by the system as this call goes through
            yield backend.accept (request.link, digits ());
            destroy ();
        } catch (GLib.Error e) {
            error_label.label = e.message;
            error_label.visible = true;
            accept_button.sensitive = true;
            entry.grab_focus ();
        }
    }
}
