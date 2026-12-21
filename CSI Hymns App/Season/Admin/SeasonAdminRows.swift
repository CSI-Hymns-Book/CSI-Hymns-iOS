import SwiftUI
#if canImport(Supabase)
import Supabase
#endif

/// Writes the admin season settings: to this device's local admin config in Local Override Mode,
/// otherwise to the app_config table (insert-or-update, since the keys may be new).
@MainActor
enum SeasonAdminStore {
    static func save(key: String, value: ConfigVal, localValue: Any, localOverride: Bool) async throws {
        if localOverride {
            let defaults = UserDefaults.standard
            let saved = defaults.data(forKey: SeasonConfig.adminLocalConfigKey)
                .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let updated = SeasonConfig.settingLocal(localValue, for: key, in: saved)
            let data = try JSONSerialization.data(withJSONObject: updated, options: [])
            defaults.set(data, forKey: SeasonConfig.adminLocalConfigKey)
            SeasonService.shared.localConfigChanged()
            return
        }
        #if canImport(Supabase)
        try await SupabaseService.instance.client.from("app_config")
            .upsert(ConfigRow(key: key, value: value), onConflict: "key")
            .execute()
        await AppConfigService.shared.refresh()
        #endif
    }

    /// The live server push version, so a stale screen can not move it backwards.
    static func liveForcePushVersion() async throws -> Int? {
        #if canImport(Supabase)
        let rows: [AppConfigRow] = try await SupabaseService.instance.client.from("app_config")
            .select("key, value")
            .eq("key", value: SeasonConfig.forcePushVersionKey)
            .execute()
            .value
        return rows.first?.value.intValue
        #else
        return nil
        #endif
    }
}

/// Admin setting: Lent to Pentecost theme mode (automatic, off, or force one season to preview).
struct SeasonModeRow: View {
    let current: SeasonMode
    let onSelect: (SeasonMode) -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Season theme (Lent to Pentecost)").font(.headline)
                Text("Now: \(seasonModeLabel(current)). Force a season to preview it on every phone.")
                    .font(.caption).foregroundColor(.gray)
            }
            Spacer(minLength: 8)
            Menu("Change") {
                ForEach(SeasonMode.allOptions, id: \.self) { mode in
                    Button(seasonModeLabel(mode)) {
                        if mode != current { onSelect(mode) }
                    }
                }
            }
            .buttonStyle(.bordered)
            .simultaneousGesture(TapGesture().onEnded { AppHaptics.tap() })
        }
        .padding(.vertical, 4)
    }
}

/// Admin action: switch the season theme back on for every phone once.
struct ForceSeasonPushRow: View {
    let currentVersion: Int
    let onPush: (Int) -> Void
    @State private var confirm = false

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Force season theme push").font(.headline)
                Text("Push version: \(currentVersion). Turns the season theme back on for users who switched it off.")
                    .font(.caption).foregroundColor(.gray)
            }
            Spacer(minLength: 8)
            Button("Force push") {
                AppHaptics.tap()
                confirm = true
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.vertical, 4)
        .alert("Force season theme push?", isPresented: $confirm) {
            Button("Cancel", role: .cancel) { }
            Button("Push") { onPush(currentVersion + 1) }
        } message: {
            Text("Every phone will turn the season theme back on once, overriding users who switched it off. They can still switch it off afterwards.")
        }
    }
}
