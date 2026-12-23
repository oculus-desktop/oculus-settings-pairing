/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

public class Pairing.Plug : Switchboard.Plug {
    private Pairing.Page? page = null;

    public Plug () {
        GLib.Intl.bindtextdomain (GETTEXT_PACKAGE, LOCALEDIR);
        GLib.Intl.bind_textdomain_codeset (GETTEXT_PACKAGE, "UTF-8");

        var settings = new Gee.TreeMap<string, string?> (null, null);
        settings.set ("network/paired-computers", null);
        Object (category: Category.NETWORK,
                code_name: "com.oculusdesktop.settings.pairing",
                display_name: _("Paired Computers"),
                description: _("Pair your own computers to sign in to them and let apps use them"),
                icon: "com.oculusdesktop.settings.pairing",
                supported_settings: settings);
    }

    public override Gtk.Widget get_widget () {
        if (page == null) {
            page = new Pairing.Page (new Pairing.DBusBackend ());
        }
        return page;
    }

    public override void shown () {
    }

    public override void hidden () {
    }

    public override void search_callback (string location) {
    }

    public override async Gee.TreeMap<string, string> search (string search) {
        var results = new Gee.TreeMap<string, string> ((GLib.CompareDataFunc<string>) strcmp, (Gee.EqualDataFunc<string>) str_equal);
        results.set ("%s → %s".printf (display_name, _("Pair a Computer")), "");
        return results;
    }
}

public Switchboard.Plug get_plug (Module module) {
    debug ("Activating Paired Computers plug");
    return new Pairing.Plug ();
}
