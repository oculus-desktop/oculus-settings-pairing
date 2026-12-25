/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

// The person's other computers, paired with this account. The service (oculus-pairingd) does everything.
public class Pairing.Page : Gtk.Box {
    public Backend backend { get; construct; }

    private Adw.HeaderBar headerbar;
    private Gtk.Button back_button;
    private Gtk.Stack stack;
    private Gtk.ListBox list;
    private Gtk.Box requests_box;
    private Gtk.Label message;
    private Gtk.Label waiting_label;
    private Gtk.Button pair_button;
    private State? state = null;
    private uint refresh_timer = 0;
    private string shown_detail = "";

    public Page (Backend backend) {
        Object (backend: backend);
    }

    construct {
        orientation = VERTICAL;

        back_button = new Gtk.Button.with_label (_("Paired Computers")) {
            visible = false
        };
        back_button.add_css_class (Granite.STYLE_CLASS_BACK_BUTTON);
        back_button.clicked.connect (show_list);

        headerbar = new Adw.HeaderBar () {
            show_title = false
        };
        headerbar.add_css_class (Granite.STYLE_CLASS_FLAT);
        headerbar.pack_start (back_button);

        message = new Gtk.Label ("") {
            halign = START,
            xalign = 0,
            wrap = true,
            visible = false
        };
        message.add_css_class (Granite.CssClass.DIM);

        requests_box = new Gtk.Box (VERTICAL, 6) {
            visible = false
        };

        list = new Gtk.ListBox () {
            overflow = HIDDEN,
            selection_mode = NONE
        };
        list.add_css_class (Granite.STYLE_CLASS_RICH_LIST);
        list.add_css_class (Granite.STYLE_CLASS_CARD);
        list.add_css_class (Granite.STYLE_CLASS_ROUNDED);
        list.set_placeholder (new Granite.Placeholder (_("No Paired Computers")) {
            description = _("Pair another computer of yours to sign in to it without typing a password, and to let apps use its power.")
        });
        list.row_activated.connect ((row) => show_detail (state.pairs[row.get_index ()]));

        waiting_label = new Gtk.Label ("") {
            halign = START,
            xalign = 0,
            wrap = true,
            visible = false
        };
        waiting_label.add_css_class (Granite.CssClass.DIM);

        var box = new Gtk.Box (VERTICAL, 12);
        box.append (message);
        box.append (requests_box);
        box.append (list);
        box.append (waiting_label);

        var list_view = new ListView () {
            child = box
        };
        pair_button = list_view.add_button (_("Pair a Computer…"));
        pair_button.add_css_class (Granite.CssClass.SUGGESTED);
        pair_button.clicked.connect (() => new PairDialog ((Gtk.Window) get_root (), backend).present ());

        stack = new Gtk.Stack () {
            transition_type = SLIDE_LEFT_RIGHT,
            vexpand = true
        };
        stack.add_named (list_view, "list");

        append (headerbar);
        append (stack);

        backend.changed.connect (() => refresh.begin ());
        refresh_timer = Timeout.add_seconds (5, () => {
            refresh.begin ();
            return Source.CONTINUE;
        });
        destroy.connect (() => Source.remove (refresh_timer));
        refresh.begin ();
    }

    public async void refresh () {
        try {
            state = yield backend.get_state ();
        } catch (GLib.Error e) {
            state = null;
            message.label = _("Pairing isn't available: %s").printf (e.message);
            message.visible = true;
            return;
        }
        message.visible = false;
        if (!state.tailscale) {
            message.label = _("Tailscale isn't connected. Connect it in Network to pair computers.");
            message.visible = true;
        } else if (state.eligible != "") {
            message.label = state.eligible;
            message.visible = true;
        }
        pair_button.sensitive = state.tailscale && state.eligible == "";

        // Pairings
        Gtk.Widget? child;
        // Row by row: the list's first child may be its placeholder
        Gtk.ListBoxRow? row;
        while ((row = list.get_row_at_index (0)) != null) {
            list.remove (row);
        }
        foreach (var pair in state.pairs) {
            list.append (row_for (pair));
        }

        // Requests from other computers
        while ((child = requests_box.get_first_child ()) != null) {
            requests_box.remove (child);
        }
        foreach (var request in state.requests) {
            requests_box.append (request_banner (request));
        }
        requests_box.visible = state.requests.size > 0;

        // Unpairings the other computer has not heard about yet
        if (state.waiting.size > 0) {
            waiting_label.label = _("Waiting for %s: will finish when it is on").printf (string.joinv (", ", state.waiting.to_array ()));
            waiting_label.visible = true;
        } else {
            waiting_label.visible = false;
        }
    }

    private Gtk.Widget row_for (PairInfo pair) {
        var title = new Gtk.Label (pair.peer_name) {
            halign = START,
            xalign = 0
        };
        var detail = new Gtk.Label (_("Account %s · %s").printf (pair.peer_account, pair.online ? _("On") : _("Not on right now"))) {
            halign = START,
            xalign = 0
        };
        detail.add_css_class (Granite.CssClass.DIM);
        detail.add_css_class (Granite.STYLE_CLASS_SMALL_LABEL);
        var text = new Gtk.Box (VERTICAL, 2) {
            hexpand = true,
            valign = CENTER
        };
        text.append (title);
        text.append (detail);
        var box = new Gtk.Box (HORIZONTAL, 12);
        box.append (new Gtk.Image.from_icon_name ("com.oculusdesktop.settings.pairing.computer") { pixel_size = 32 });
        box.append (text);
        box.append (new Gtk.Image.from_icon_name ("go-next-symbolic"));
        return new Gtk.ListBoxRow () { child = box };
    }

    private Gtk.Widget request_banner (RequestInfo request) {
        var label = new Gtk.Label (_("%s wants to pair with your account").printf (request.peer_name)) {
            halign = START,
            xalign = 0,
            hexpand = true,
            wrap = true
        };
        var review = new Gtk.Button.with_label (_("Review…"));
        review.add_css_class (Granite.CssClass.SUGGESTED);
        review.clicked.connect (() => new RequestDialog ((Gtk.Window) get_root (), backend, request).present ());
        var box = new Gtk.Box (HORIZONTAL, 12) {
            margin_top = 12,
            margin_bottom = 12,
            margin_start = 12,
            margin_end = 12
        };
        box.append (label);
        box.append (review);
        var card = new Gtk.Box (VERTICAL, 0);
        card.add_css_class (Granite.STYLE_CLASS_CARD);
        card.add_css_class (Granite.STYLE_CLASS_ROUNDED);
        card.append (box);
        return card;
    }

    public void show_detail (PairInfo pair) {
        var existing = stack.get_child_by_name ("detail");
        if (existing != null) {
            stack.remove (existing);
        }
        var view = new DetailView (backend, pair);
        view.unpaired.connect (() => {
            show_list ();
            refresh.begin ();
        });
        stack.add_named (view, "detail");
        shown_detail = pair.id;
        stack.visible_child_name = "detail";
        // The back button leads to the list here, in place of the one that leaves the plug
        headerbar.show_back_button = false;
        back_button.visible = true;
    }

    public void show_list () {
        stack.visible_child_name = "list";
        shown_detail = "";
        headerbar.show_back_button = true;
        back_button.visible = false;
    }
}

private class Pairing.ListView : Switchboard.SettingsPage {
    public ListView () {
        Object (
            title: _("Paired Computers"),
            icon: new ThemedIcon ("com.oculusdesktop.settings.pairing"),
            description: _("Pair your own computers over Tailscale to sign in to them without a password and let apps use them.")
        );
    }
}
