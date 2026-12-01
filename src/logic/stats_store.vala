/* stats_store.vala
 *
 * Модель и хранилище статистики игроков.
 * Хранение — INI-файл (GLib.KeyFile), без внешних зависимостей.
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

namespace Longbackgammon {

/** Типы побед в Длинных нардах. */
public enum VictoryType {
    OIN,
    MARS,
    HOME_MARS;

    /** Иконка типа победы (настраивается в GameConfig). */
    public string icon () {
        switch (this) {
        case HOME_MARS: return GameConfig.ICON_HOME_MARS_VICTORY;
        case MARS: return GameConfig.ICON_MARS_VICTORY;
        default: return GameConfig.ICON_OIN_VICTORY;
        }
    }

    /** Очки за победу данного типа. */
    public int points () {
        switch (this) {
        case HOME_MARS: return 3;
        case MARS: return 2;
        default: return 1;
        }
    }

    public bool is_mars_or_home_mars () {
        return this != OIN;
    }
}

/** Статистика конкретного игрока. */
public class PlayerStats : Object {
    public int games_played = 0;
    public int losses = 0;
    public int oin_victories = 0;
    public int mars_victories = 0;
    public int home_mars_victories = 0;

    public PlayerStats (int games_played = 0, int losses = 0, int oin_victories = 0,
                        int mars_victories = 0, int home_mars_victories = 0) {
        this.games_played = games_played;
        this.losses = losses;
        this.oin_victories = oin_victories;
        this.mars_victories = mars_victories;
        this.home_mars_victories = home_mars_victories;
    }

    public int total_points {
        get { return (oin_victories * 1) + (mars_victories * 2) + (home_mars_victories * 3) - losses; }
    }

    public double win_rate {
        get {
            var total_wins = oin_victories + mars_victories + home_mars_victories;
            if (games_played <= 0) {
                return 0.0;
            }
            return ((double) total_wins / (double) games_played) * 100.0;
        }
    }
}

/** Глобальное хранилище статистики (Singleton). */
public class StatsStore : Object {
    private static StatsStore? _shared = null;

    public static StatsStore shared () {
        if (_shared == null) {
            _shared = new StatsStore ();
        }
        return _shared;
    }

    /**
     * 10 предустановленных игроков со сбалансированной статистикой для таблицы рекордов.
     */
    public static HashTable<string, PlayerStats> default_players () {
        var map = new HashTable<string, PlayerStats> (str_hash, str_equal);
        map.insert ("Oliver", new PlayerStats (74, 23, 33, 16, 2));
        map.insert ("Emma",   new PlayerStats (72, 23, 32, 16, 1));
        map.insert ("Lucas",  new PlayerStats (70, 24, 30, 15, 1));
        map.insert ("Sophia", new PlayerStats (67, 24, 28, 14, 1));
        map.insert ("Liam",   new PlayerStats (64, 24, 26, 13, 1));
        map.insert ("Noah",   new PlayerStats (61, 24, 24, 12, 1));
        map.insert ("Mia",    new PlayerStats (57, 23, 23, 10, 1));
        map.insert ("Ethan",  new PlayerStats (52, 22, 20,  9, 1));
        map.insert ("Chloe",  new PlayerStats (48, 21, 18,  9, 0));
        map.insert ("Leo",    new PlayerStats (40, 18, 15,  7, 0));
        return map;
    }

    public signal void changed ();

    public HashTable<string, PlayerStats> player_stats;

    public StatsStore () {
        player_stats = new HashTable<string, PlayerStats> (str_hash, str_equal);
        load ();
    }

    /** Фиксация победы игрока. */
    public void record_victory (string player_name, VictoryType type) {
        var stats = player_stats.lookup (player_name);
        if (stats == null) {
            stats = new PlayerStats ();
        }
        stats.games_played++;
        switch (type) {
        case VictoryType.OIN:
            stats.oin_victories++;
            break;
        case VictoryType.MARS:
            stats.mars_victories++;
            break;
        case VictoryType.HOME_MARS:
            stats.home_mars_victories++;
            break;
        }
        player_stats.insert (player_name, stats);
        save ();
        changed ();
    }

    /** Фиксация поражения. */
    public void record_loss (string player_name) {
        var stats = player_stats.lookup (player_name);
        if (stats == null) {
            stats = new PlayerStats ();
        }
        stats.games_played++;
        stats.losses++;
        player_stats.insert (player_name, stats);
        save ();
        changed ();
    }

    public void reset () {
        player_stats.remove_all ();
        save ();
        changed ();
    }

    /** Возвращает количество звёзд игрока (с учётом обрезки пробелов и без учёта регистра). */
    public int player_stars (string name) {
        var direct = player_stats.lookup (name);
        if (direct != null) {
            return int.max (0, direct.total_points);
        }
        var trimmed = name.strip ();
        var by_trimmed = player_stats.lookup (trimmed);
        if (by_trimmed != null) {
            return int.max (0, by_trimmed.total_points);
        }
        var lower = trimmed.down ();
        int found = 0;
        player_stats.foreach ((k, st) => {
            if (k.strip ().down () == lower) {
                found = int.max (0, st.total_points);
            }
        });
        return found;
    }

    // MARK: - Сохранение/загрузка (INI)

    private void save () {
        var keyfile = new KeyFile ();
        var list = new PlayerStatsEntry[0];
        player_stats.foreach ((name, stats) => {
            list += new PlayerStatsEntry (name, stats);
        });
        keyfile.set_integer ("stats", "count", list.length);

        for (var i = 0; i < list.length; i++) {
            var prefix = "p%d".printf (i);
            keyfile.set_string (prefix, "name", list[i].name);
            keyfile.set_integer (prefix, "games_played", list[i].stats.games_played);
            keyfile.set_integer (prefix, "losses", list[i].stats.losses);
            keyfile.set_integer (prefix, "oin", list[i].stats.oin_victories);
            keyfile.set_integer (prefix, "mars", list[i].stats.mars_victories);
            keyfile.set_integer (prefix, "home_mars", list[i].stats.home_mars_victories);
        }

        StoragePaths.write_text_file (StoragePaths.file_path (GameConfig.STATS_FILE_NAME), keyfile.to_data ());
    }

    private void load () {
        var text = StoragePaths.read_text_file (StoragePaths.file_path (GameConfig.STATS_FILE_NAME));
        if (text != null && text != "") {
            var keyfile = new KeyFile ();
            try {
                if (keyfile.load_from_data (text, text.length, GLib.KeyFileFlags.NONE)) {
                    var n = keyfile.get_integer ("stats", "count");
                    for (var i = 0; i < n; i++) {
                        var prefix = "p%d".printf (i);
                        if (!keyfile.has_group (prefix)) {
                            continue;
                        }
                        var name = keyfile.get_string (prefix, "name");
                        var stats = new PlayerStats ();
                        stats.games_played = keyfile.get_integer (prefix, "games_played");
                        stats.losses = keyfile.get_integer (prefix, "losses");
                        stats.oin_victories = keyfile.get_integer (prefix, "oin");
                        stats.mars_victories = keyfile.get_integer (prefix, "mars");
                        stats.home_mars_victories = keyfile.get_integer (prefix, "home_mars");
                        player_stats.insert (name, stats);
                    }
                }
            } catch (Error e) {
                warning ("Stats load error: %s", e.message);
            }
        }
        ensure_default_players_exist ();
    }

    /**
     * Проверяет наличие 10 предустановленных игроков.
     * Если игрок отсутствует (при чистой установке или обновлении), он добавляется в статистику.
     * Также корректирует старые значения с завышенным марсом или win_rate.
     */
    public void ensure_default_players_exist () {
        bool did_modify = false;
        var defaults = default_players ();
        defaults.foreach ((name, default_stat) => {
            var existing = player_stats.lookup (name);
            if (existing != null) {
                if (existing.win_rate > 69.5 || existing.mars_victories > existing.oin_victories || existing.games_played < 40) {
                    player_stats.insert (name, default_stat);
                    did_modify = true;
                }
            } else {
                player_stats.insert (name, default_stat);
                did_modify = true;
            }
        });
        if (did_modify) {
            save ();
        }
    }
}
/** Вспомогательная связка имя → статистика для сериализации. */
public class PlayerStatsEntry {
    public string name;
    public PlayerStats stats;

    public PlayerStatsEntry (string name, PlayerStats stats) {
        this.name = name;
        this.stats = stats;
    }
}

} /* namespace Longbackgammon */