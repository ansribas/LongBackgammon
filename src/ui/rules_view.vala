/* rules_view.vala
 *
 * Справочник классических правил длинных нард.
 * Включает быструю навигацию по разделам (сетка 4×2), визуальные карточки,
 * миниатюры игральных костей, бейджи и индикаторы очков победы со звёздами.
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

namespace Longbackgammon {

/**
 * Окно правил игры с быстрой навигацией и визуальными карточками по разделам:
 * цель, перемещение, кубики, правило головы, запрет запирания, дом, исходы и совет.
 */
public class RulesView : PopupView {
    private Gtk.ScrolledWindow scroller;
    private Gtk.Box content_box;
    private Gtk.Button[] nav_buttons;
    private Gtk.Widget[] section_widgets;
    private int active_index = 0;
    private uint scroll_timer = 0;

    public RulesView () {
        base (600);
        remove_css_class ("lb-popup");
        add_css_class ("lb-popup");
        add_css_class ("lb-popup-rules");

        // Шапка окна
        var header = new PopupHeader (Localization.rules_title (), true);
        header.close_button.clicked.connect (() => { close_requested (); });
        append (header);
        append (new Gtk.Separator (Gtk.Orientation.HORIZONTAL));

        // Быстрая навигация по разделам (сетка 4 колонки × 2 строки без горизонтальной прокрутки)
        string[,] nav_items = {
            { "🎯", Localization.rules_goal_title () },
            { "🔄", Localization.rules_movement_title () },
            { "🎲", Localization.rules_dice_title () },
            { "📍", Localization.rules_head_title () },
            { "🚫", Localization.rules_block_title () },
            { "🏠", Localization.rules_home_title () },
            { "🏆", Localization.rules_victory_title () },
            { "💡", Localization.rules_tip_title () }
        };

        var nav_wrap = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        nav_wrap.add_css_class ("lb-rules-nav");
        var nav_grid = new Gtk.Grid ();
        nav_grid.column_homogeneous = true;
        nav_grid.column_spacing = 6;
        nav_grid.row_spacing = 6;
        nav_grid.margin_start = 14;
        nav_grid.margin_end = 14;
        nav_grid.margin_top = 8;
        nav_grid.margin_bottom = 8;

        nav_buttons = new Gtk.Button[8];
        for (int i = 0; i < 8; i++) {
            int idx = i;
            var btn = new Gtk.Button ();
            btn.add_css_class ("lb-rules-nav-btn");
            if (idx == 0) {
                btn.add_css_class ("active");
            }
            btn.set_cursor_from_name ("pointer");

            var inner = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 5);
            inner.halign = Gtk.Align.CENTER;
            inner.append (UiKit.label (nav_items[i, 0], "lb-caption"));
            var title_lbl = UiKit.label (nav_items[i, 1], "lb-caption");
            title_lbl.ellipsize = Pango.EllipsizeMode.END;
            title_lbl.single_line_mode = true;
            inner.append (title_lbl);
            btn.set_child (inner);

            btn.clicked.connect (() => {
                select_section (idx);
            });

            nav_buttons[i] = btn;
            nav_grid.attach (btn, i % 4, i / 4, 1, 1);
        }
        nav_wrap.append (nav_grid);
        append (nav_wrap);
        append (new Gtk.Separator (Gtk.Orientation.HORIZONTAL));

        // Вертикальная область прокрутки с 8 карточками
        content_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 18);
        content_box.margin_start = 16;
        content_box.margin_end = 16;
        content_box.margin_top = 16;
        content_box.margin_bottom = 80;

        section_widgets = new Gtk.Widget[8];
        section_widgets[0] = build_goal_section ();
        section_widgets[1] = build_movement_section ();
        section_widgets[2] = build_dice_section ();
        section_widgets[3] = build_head_section ();
        section_widgets[4] = build_block_section ();
        section_widgets[5] = build_home_section ();
        section_widgets[6] = build_victory_section ();
        section_widgets[7] = build_tip_section ();

        for (int i = 0; i < 8; i++) {
            content_box.append (section_widgets[i]);
        }

        scroller = new Gtk.ScrolledWindow ();
        scroller.hscrollbar_policy = Gtk.PolicyType.NEVER;
        scroller.propagate_natural_height = true;
        scroller.vexpand = true;
        scroller.set_child (content_box);
        append (scroller);

        // Подвал с кнопкой закрытия
        append (new Gtk.Separator (Gtk.Orientation.HORIZONTAL));
        var close = UiKit.button (Localization.settings_close_button (), "lb-btn-blue");
        close.halign = Gtk.Align.CENTER;
        close.margin_top = 12;
        close.margin_bottom = 12;
        close.clicked.connect (() => { close_requested (); });
        append (close);
    }

    public override void dispose () {
        if (scroll_timer != 0) {
            Source.remove (scroll_timer);
            scroll_timer = 0;
        }
        base.dispose ();
    }

    private void select_section (int idx) {
        if (idx < 0 || idx >= section_widgets.length) {
            return;
        }
        if (active_index >= 0 && active_index < nav_buttons.length) {
            nav_buttons[active_index].remove_css_class ("active");
        }
        active_index = idx;
        nav_buttons[active_index].add_css_class ("active");

        Graphene.Point pt;
        if (!section_widgets[idx].compute_point (content_box, Graphene.Point () { x = 0, y = 0 }, out pt)) {
            return;
        }
        var adj = scroller.vadjustment;
        double max_scroll = double.max (0.0, adj.upper - adj.page_size);
        double target_val = double.max (0.0, double.min (max_scroll, pt.y + 4.0));
        double start_val = adj.value;

        if (scroll_timer != 0) {
            Source.remove (scroll_timer);
            scroll_timer = 0;
        }
        if (Math.fabs (target_val - start_val) < 1.0) {
            adj.value = target_val;
            return;
        }

        int64 start_us = GLib.get_monotonic_time ();
        double duration_us = 260000.0;
        scroll_timer = Timeout.add (16, () => {
            double t = (double) (GLib.get_monotonic_time () - start_us) / duration_us;
            if (t >= 1.0) {
                adj.value = target_val;
                scroll_timer = 0;
                return Source.REMOVE;
            }
            // Ease-in-out cubic
            double eased = (t < 0.5)
                ? 4.0 * t * t * t
                : 1.0 - Math.pow (-2.0 * t + 2.0, 3.0) / 2.0;
            adj.value = start_val + (target_val - start_val) * eased;
            return Source.CONTINUE;
        });
    }

    // MARK: - 1. Цель игры
    private Gtk.Widget build_goal_section () {
        var body = new Gtk.Box (Gtk.Orientation.VERTICAL, 12);
        body.append (make_body_label (Localization.rules_goal_text (), "lb-rule-body-med"));

        var badges = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 10);
        badges.append (make_goal_badge ("circle.circle.fill", Localization.rules_badge_15_checkers (), "purple", AdwColors.PURPLE));
        badges.append (make_goal_badge ("arrow.triangle.2.circlepath", Localization.rules_badge_full_lap (), "blue", AdwColors.BLUE));
        badges.append (make_goal_badge ("flag.checkered", Localization.rules_badge_bear_off_first (), "green", "#26a269"));
        body.append (badges);

        return make_rule_card (Localization.rules_goal_title (), "🎯", "purple", body);
    }

    // MARK: - 2. Передвижение фишек
    private Gtk.Widget build_movement_section () {
        var body = new Gtk.Box (Gtk.Orientation.VERTICAL, 10);

        var banner = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
        banner.add_css_class ("lb-rule-banner-blue");
        banner.append (new SFIcon ("arrow.counterclockwise.circle.fill", 14, UiKit.rgba (AdwColors.BLUE)));
        var bl = UiKit.label (Localization.rules_badge_counter_clockwise (), "");
        bl.hexpand = true;
        banner.append (bl);
        body.append (banner);

        var lines = parse_bullets (Localization.rules_movement_text ());
        var list = new Gtk.Box (Gtk.Orientation.VERTICAL, 8);
        for (int i = 0; i < lines.length; i++) {
            list.append (make_bullet_item (i + 1, lines[i]));
        }
        body.append (list);

        return make_rule_card (Localization.rules_movement_title (), "🔄", "blue", body);
    }

    // MARK: - 3. Бросок кубиков и дубли
    private Gtk.Widget build_dice_section () {
        var body = new Gtk.Box (Gtk.Orientation.VERTICAL, 12);

        // Визуальный блок: обычный бросок + дубль
        var strip = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 12);

        var normal_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
        normal_box.add_css_class ("lb-rule-dice-box");
        normal_box.append (new DiceMiniWidget (3, 28));
        normal_box.append (new DiceMiniWidget (5, 28));
        var normal_text = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
        normal_text.valign = Gtk.Align.CENTER;
        normal_text.append (UiKit.label (Localization.rules_badge_dice_example (), "lb-subheadline lb-headline"));
        normal_text.append (UiKit.label (Localization.rules_badge_dice_sum (), "lb-caption lb-secondary"));
        normal_box.append (normal_text);
        strip.append (normal_box);

        var double_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
        double_box.add_css_class ("lb-rule-dice-box");
        double_box.add_css_class ("double");
        double_box.append (new DiceMiniWidget (6, 28));
        double_box.append (new DiceMiniWidget (6, 28));
        var double_text = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
        double_text.valign = Gtk.Align.CENTER;
        var double_head = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 4);
        double_head.append (UiKit.label (Localization.rules_badge_double (), "lb-subheadline lb-headline"));
        double_head.append (UiKit.label ("4×", "lb-rule-4x", 0.5f));
        double_text.append (double_head);
        double_text.append (UiKit.label (Localization.rules_badge_double_moves (), "lb-caption lb-secondary"));
        double_box.append (double_text);
        strip.append (double_box);

        body.append (strip);

        var lines = parse_bullets (Localization.rules_dice_text ());
        var list = new Gtk.Box (Gtk.Orientation.VERTICAL, 8);
        for (int i = 0; i < lines.length; i++) {
            list.append (make_bullet_item (i + 1, lines[i]));
        }
        body.append (list);

        return make_rule_card (Localization.rules_dice_title (), "🎲", "orange", body);
    }

    // MARK: - 4. Ход с головы
    private Gtk.Widget build_head_section () {
        var body = new Gtk.Box (Gtk.Orientation.VERTICAL, 10);
        var lines = parse_bullets (Localization.rules_head_text ());

        if (lines.length > 0) {
            var main_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 10);
            main_box.add_css_class ("lb-rule-head-main");
            var num = UiKit.label ("1", "lb-rule-head-num", 0.5f);
            num.valign = Gtk.Align.START;
            main_box.append (num);
            var lbl = make_body_label (lines[0], "lb-rule-body-med");
            lbl.hexpand = true;
            main_box.append (lbl);
            body.append (main_box);
        }

        if (lines.length > 1) {
            var exc_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 10);
            exc_box.add_css_class ("lb-rule-head-exc");
            var bolt = new SFIcon ("bolt.fill", 18, UiKit.rgba (AdwColors.ORANGE));
            bolt.valign = Gtk.Align.START;
            bolt.margin_top = 2;
            exc_box.append (bolt);

            var right = new Gtk.Box (Gtk.Orientation.VERTICAL, 6);
            right.hexpand = true;
            right.append (make_body_label (lines[1], "lb-rule-body-med"));

            var doubles_row = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
            doubles_row.append (make_exception_double_badge (3));
            doubles_row.append (make_exception_double_badge (4));
            doubles_row.append (make_exception_double_badge (6));
            var two_lbl = UiKit.label (Localization.rules_badge_two_checkers (), "lb-caption-bold lb-orange");
            two_lbl.valign = Gtk.Align.CENTER;
            doubles_row.append (two_lbl);
            right.append (doubles_row);

            exc_box.append (right);
            body.append (exc_box);
        }

        return make_rule_card (Localization.rules_head_title (), "📍", "indigo", body);
    }

    // MARK: - 5. Запирание (Блок / Забор)
    private Gtk.Widget build_block_section () {
        var body = new Gtk.Box (Gtk.Orientation.VERTICAL, 10);
        var lines = parse_bullets (Localization.rules_block_text ());

        if (lines.length > 0) {
            var first_row = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
            var shield = new SFIcon ("shield.lefthalf.filled", 16, UiKit.rgba (AdwColors.BLUE));
            shield.valign = Gtk.Align.START;
            shield.margin_top = 2;
            first_row.append (shield);
            var lbl = make_body_label (lines[0], "lb-rule-body");
            lbl.hexpand = true;
            first_row.append (lbl);
            body.append (first_row);
        }

        if (lines.length > 1) {
            var warn_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 10);
            warn_box.add_css_class ("lb-rule-block-warn");
            var oct = new SFIcon ("exclamationmark.octagon.fill", 18, UiKit.rgba (AdwColors.RED));
            oct.valign = Gtk.Align.START;
            oct.margin_top = 2;
            warn_box.append (oct);
            var lbl = make_body_label (lines[1], "lb-rule-body-semi");
            lbl.hexpand = true;
            warn_box.append (lbl);
            body.append (warn_box);
        }

        return make_rule_card (Localization.rules_block_title (), "🚫", "red", body);
    }

    // MARK: - 6. Дом и выбрасывание
    private Gtk.Widget build_home_section () {
        var body = new Gtk.Box (Gtk.Orientation.VERTICAL, 10);

        var flow = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
        flow.append (make_goal_badge ("house.fill", Localization.rules_badge_home_points (), "teal", AdwColors.TEAL));
        var arrow = new SFIcon ("arrow.right", 12, null, 0.55);
        arrow.valign = Gtk.Align.CENTER;
        flow.append (arrow);
        flow.append (make_goal_badge ("arrow.up.right.square.fill", Localization.rules_badge_all_in_home (), "green", "#26a269"));
        body.append (flow);

        var lines = parse_bullets (Localization.rules_home_text ());
        var list = new Gtk.Box (Gtk.Orientation.VERTICAL, 8);
        for (int i = 0; i < lines.length; i++) {
            list.append (make_bullet_item (i + 1, lines[i]));
        }
        body.append (list);

        return make_rule_card (Localization.rules_home_title (), "🏠", "teal", body);
    }

    // MARK: - 7. Типы побед и подсчёт очков
    private Gtk.Widget build_victory_section () {
        var body = new Gtk.Box (Gtk.Orientation.VERTICAL, 8);
        var lines = parse_bullets (Localization.rules_victory_text ());

        if (lines.length > 0) {
            body.append (make_victory_row (1, 1, lines[0], "blue"));
        }
        if (lines.length > 1) {
            body.append (make_victory_row (2, 2, lines[1], "orange"));
        }
        if (lines.length > 2) {
            body.append (make_victory_row (3, 3, lines[2], "red"));
        }

        return make_rule_card (Localization.rules_victory_title (), "🏆", "yellow", body);
    }

    // MARK: - 8. Совет по тактике
    private Gtk.Widget build_tip_section () {
        var card = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 12);
        card.add_css_class ("lb-rule-tip-card");

        var icon_wrap = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
        icon_wrap.add_css_class ("lb-rule-tip-icon");
        icon_wrap.width_request = 38;
        icon_wrap.height_request = 38;
        icon_wrap.hexpand = false;
        icon_wrap.vexpand = false;
        icon_wrap.halign = Gtk.Align.START;
        icon_wrap.valign = Gtk.Align.START;
        var bulb = new SFIcon ("lightbulb.fill", 22, UiKit.rgba (AdwColors.ORANGE));
        bulb.halign = Gtk.Align.CENTER;
        bulb.valign = Gtk.Align.CENTER;
        bulb.hexpand = true;
        bulb.vexpand = true;
        icon_wrap.append (bulb);
        card.append (icon_wrap);

        var text_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 4);
        text_box.hexpand = true;
        text_box.append (UiKit.label (Localization.rules_tip_title (), "lb-headline lb-orange"));
        text_box.append (make_body_label (Localization.rules_tip_text (), "lb-rule-body"));
        card.append (text_box);

        return card;
    }

    // MARK: - Вспомогательные компоненты

    private static Gtk.Widget make_rule_card (string title, string icon, string accent_class, Gtk.Widget content) {
        var card = new Gtk.Box (Gtk.Orientation.VERTICAL, 12);
        card.add_css_class ("lb-rule-card");

        var head = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 10);
        var icon_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
        icon_box.add_css_class ("lb-rule-icon-box");
        icon_box.add_css_class (accent_class);
        icon_box.width_request = 38;
        icon_box.height_request = 38;
        icon_box.hexpand = false;
        icon_box.vexpand = false;
        icon_box.halign = Gtk.Align.START;
        icon_box.valign = Gtk.Align.CENTER;
        var icon_lbl = UiKit.label (icon, "lb-title2", 0.5f);
        icon_lbl.hexpand = true;
        icon_lbl.halign = Gtk.Align.CENTER;
        icon_lbl.valign = Gtk.Align.CENTER;
        icon_box.append (icon_lbl);
        head.append (icon_box);

        var title_lbl = UiKit.label (title, "lb-title3");
        title_lbl.wrap = true;
        title_lbl.hexpand = true;
        title_lbl.valign = Gtk.Align.CENTER;
        head.append (title_lbl);

        card.append (head);
        card.append (content);
        return card;
    }

    private static Gtk.Widget make_bullet_item (int number, string text) {
        var row = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 10);
        var badge = UiKit.label (number.to_string (), "lb-rule-bullet-num", 0.5f);
        badge.valign = Gtk.Align.START;
        badge.margin_top = 1;
        row.append (badge);

        var lbl = make_body_label (text, "lb-rule-body");
        lbl.hexpand = true;
        row.append (lbl);
        return row;
    }

    private static Gtk.Widget make_goal_badge (string glyph, string text, string color_class, string icon_hex) {
        var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 5);
        box.add_css_class ("lb-rule-badge");
        box.add_css_class (color_class);
        var ic = new SFIcon (glyph, 12, UiKit.rgba (icon_hex));
        ic.valign = Gtk.Align.CENTER;
        box.append (ic);
        box.append (UiKit.label (text, ""));
        return box;
    }

    private static Gtk.Widget make_exception_double_badge (int val) {
        var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 2);
        box.add_css_class ("lb-rule-exc-double");
        box.append (new DiceMiniWidget (val, 20));
        box.append (new DiceMiniWidget (val, 20));
        return box;
    }

    private static Gtk.Widget make_victory_row (int points, int stars, string line, string accent_class) {
        string title = line;
        string desc = "";
        int colon_idx = line.index_of_char (':');
        if (colon_idx >= 0) {
            title = line.substring (0, colon_idx).strip ();
            desc = line.substring (colon_idx + 1).strip ();
        }

        var row = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 12);
        row.add_css_class ("lb-rule-victory-row");

        var badge = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 3);
        badge.add_css_class ("lb-rule-victory-badge");
        badge.add_css_class (accent_class);
        badge.width_request = 68;
        badge.height_request = 36;
        badge.hexpand = false;
        badge.vexpand = false;
        badge.halign = Gtk.Align.START;
        badge.valign = Gtk.Align.CENTER;

        var badge_inner = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 3);
        badge_inner.halign = Gtk.Align.CENTER;
        badge_inner.valign = Gtk.Align.CENTER;
        badge_inner.hexpand = true;
        badge_inner.append (UiKit.label ("+%d".printf (points), "lb-rule-victory-pts"));

        var stars_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 1);
        stars_box.valign = Gtk.Align.CENTER;
        for (int i = 0; i < stars; i++) {
            stars_box.append (new StarIconWidget (false, 10.0));
        }
        badge_inner.append (stars_box);
        badge.append (badge_inner);
        row.append (badge);

        var text_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
        text_box.hexpand = true;
        text_box.valign = Gtk.Align.CENTER;
        var t_lbl = UiKit.label (title, "lb-headline");
        t_lbl.wrap = true;
        text_box.append (t_lbl);
        if (desc != "") {
            var d_lbl = UiKit.label (desc, "lb-subheadline lb-secondary");
            d_lbl.wrap = true;
            d_lbl.natural_wrap_mode = Gtk.NaturalWrapMode.WORD;
            text_box.append (d_lbl);
        }
        row.append (text_box);

        return row;
    }

    private static Gtk.Label make_body_label (string text, string css_class) {
        var body = UiKit.label (text, css_class);
        body.wrap = true;
        body.natural_wrap_mode = Gtk.NaturalWrapMode.WORD;
        var attrs = new Pango.AttrList ();
        attrs.insert (Pango.attr_line_height_new_absolute (20 * Pango.SCALE));
        body.attributes = attrs;
        return body;
    }

    /** Парсит многострочный текст из локализации на отдельные пункты, убирая префикс "• ". */
    public static string[] parse_bullets (string text) {
        var result = new string[0];
        foreach (var raw_line in text.split ("\n")) {
            var line = raw_line.strip ();
            if (line == "") {
                continue;
            }
            if (line.has_prefix ("• ")) {
                line = line.substring ("• ".length).strip ();
            } else if (line.has_prefix ("•")) {
                line = line.substring ("•".length).strip ();
            }
            result += line;
        }
        return result;
    }

    public override void update_board_side (int side) {
        // Шапка ≈ 58px, панель навигации ≈ 80px, нижняя панель с кнопкой ≈ 64px
        scroller.max_content_height = int.max (120, (int) (side * 0.9) - 58 - 80 - 64);
    }
}

/** Миниатюрный виджет игральной кости для иллюстраций в окне правил. */
private class DiceMiniWidget : Gtk.DrawingArea {
    private int die_value;
    private int die_size;

    public DiceMiniWidget (int value, int size) {
        this.die_value = value;
        this.die_size = size;
        content_width = size + 4;
        content_height = size + 4;
        valign = Gtk.Align.CENTER;
        can_target = false;
        set_draw_func ((area, cr, w, h) => {
            DiceDrawing.draw_full (cr, w / 2.0, h / 2.0, (double) die_size, die_value, 1.0, true);
        });
    }
}

} /* namespace Longbackgammon */
