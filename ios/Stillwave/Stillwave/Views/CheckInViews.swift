import SwiftUI

/// Optional "How do you feel now?" on the session summary. One tap, never required.
/// The answer and an optional short note are kept with that session in History.
struct SessionCheckInView: View {
    @Environment(AppModel.self) private var model
    let recordID: UUID
    var tint: Color = Theme.accent

    @State private var mood: Mood?
    @State private var note = ""
    @State private var editingNote = false

    var body: some View {
        VStack(spacing: 12) {
            Text("How do you feel now?")
                .font(Theme.body(14))
                .foregroundStyle(Theme.secondaryText)
            HStack(spacing: 8) {
                ForEach(Mood.allCases) { option in
                    moodButton(option)
                }
            }
            Button {
                editingNote = true
            } label: {
                Label(note.isEmpty ? "Add a note" : "Edit note", systemImage: "square.and.pencil")
                    .font(Theme.label(12))
                    .foregroundStyle(Theme.tertiaryText)
            }
            .buttonStyle(.plain)
            if !note.isEmpty {
                Text(note)
                    .font(Theme.body(13))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 20)
        .onAppear {
            if let record = model.history.record(withID: recordID) {
                mood = record.moodValue
                note = record.note ?? ""
            }
        }
        .sheet(isPresented: $editingNote) {
            CheckInNoteSheet(note: $note) { save() }
                .presentationDetents([.height(280)])
                .preferredColorScheme(.dark)
        }
    }

    private func moodButton(_ option: Mood) -> some View {
        let selected = mood == option
        return Button {
            mood = selected ? nil : option
            save()
        } label: {
            VStack(spacing: 5) {
                Image(systemName: option.symbol)
                    .font(.system(size: 18, weight: .light))
                Text(option.title)
                    .font(Theme.label(10))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(selected ? Color.black.opacity(0.85) : Theme.secondaryText)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(selected ? tint : Theme.surfaceStrong))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func save() {
        model.history.setCheckIn(for: recordID, mood: mood, note: note)
    }
}

private struct CheckInNoteSheet: View {
    @Binding var note: String
    let onSave: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("A note for yourself")
                .font(Theme.title(20))
                .foregroundStyle(Theme.primaryText)
            TextField("Optional. A few words, if you like.", text: $draft, axis: .vertical)
                .lineLimit(2...4)
                .font(Theme.body(15))
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surfaceStrong))
                .focused($focused)
            HStack(spacing: 12) {
                Button("Cancel") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                Button("Save") {
                    note = String(draft.trimmingCharacters(in: .whitespacesAndNewlines)
                        .prefix(SessionHistory.maxNoteLength))
                    onSave()
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            Text("Stays on this iPhone, with this session in History.")
                .font(Theme.body(11))
                .foregroundStyle(Theme.tertiaryText)
        }
        .padding(20)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .onAppear {
            draft = note
            focused = true
        }
    }
}

// MARK: Settings sections

/// Settings › Reminders: an optional gentle daily nudge, scheduled on this iPhone.
struct ReminderSettingsSection: View {
    @AppStorage(DailyReminder.enabledKey) private var enabled = false
    @AppStorage(DailyReminder.hourKey) private var hour = DailyReminder.defaultHour
    @AppStorage(DailyReminder.minuteKey) private var minute = DailyReminder.defaultMinute
    @State private var denied = false

    var body: some View {
        Section {
            Toggle("Daily reminder", isOn: Binding(
                get: { enabled },
                set: { setEnabled($0) }
            ))
            if enabled {
                DatePicker("Time", selection: timeBinding, displayedComponents: .hourAndMinute)
            }
        } header: {
            Text("Reminders")
        } footer: {
            if denied {
                Text("Notifications are turned off for Stillwave. You can allow them in the iPhone Settings app under Notifications.")
            } else {
                Text("A gentle \"Time to unwind\" note once a day. Scheduled on this iPhone; nothing is sent anywhere.")
            }
        }
        .task {
            // Keep the toggle honest if notifications were turned off in iOS Settings.
            if enabled {
                let allowed = await Notifications.isAuthorized()
                if !allowed {
                    enabled = false
                    denied = true
                    DailyReminder.cancel()
                }
            }
        }
    }

    private var timeBinding: Binding<Date> {
        Binding<Date>(
            get: {
                var components = DateComponents()
                components.hour = hour
                components.minute = minute
                return Calendar.current.date(from: components) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                hour = parts.hour ?? DailyReminder.defaultHour
                minute = parts.minute ?? DailyReminder.defaultMinute
                if enabled { DailyReminder.schedule(hour: hour, minute: minute) }
            }
        )
    }

    private func setEnabled(_ on: Bool) {
        guard on else {
            enabled = false
            DailyReminder.cancel()
            return
        }
        enabled = true
        Task { @MainActor in
            let granted = await Notifications.requestAuthorization()
            if granted {
                denied = false
                DailyReminder.schedule(hour: hour, minute: minute)
            } else {
                enabled = false
                denied = true
            }
        }
    }
}

/// Settings › Apple Health: optional, writes Mindful Minutes only.
struct HealthSettingsSection: View {
    @AppStorage(AppleHealth.enabledKey) private var enabled = false
    @State private var denied = false

    var body: some View {
        if AppleHealth.isAvailable {
            Section {
                Toggle("Save to Apple Health", isOn: Binding(
                    get: { enabled },
                    set: { setEnabled($0) }
                ))
            } header: {
                Text("Apple Health")
            } footer: {
                if denied {
                    Text("Stillwave isn't allowed to write Mindful Minutes. You can allow it in the Health app, under your profile's privacy settings for apps.")
                } else {
                    Text("Adds each finished session to Apple Health as Mindful Minutes. Stillwave only writes this; it never reads your health data, and nothing is sent anywhere.")
                }
            }
        }
    }

    private func setEnabled(_ on: Bool) {
        guard on else {
            enabled = false
            return
        }
        enabled = true
        Task { @MainActor in
            let allowed = await AppleHealth.requestWriteAccess()
            if allowed {
                denied = false
            } else {
                enabled = false
                denied = true
            }
        }
    }
}
