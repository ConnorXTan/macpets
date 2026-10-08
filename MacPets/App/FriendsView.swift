import PetKit
import SwiftUI

/// Friends, and how you all rank: the board (this week's XP or the top
/// pets, among friends or everyone), adding a friend by username, requests
/// both ways, your friends with their pets, and anyone you've blocked.
struct FriendsRoom: View {
    @ObservedObject var friends: Friends
    @ObservedObject var account: Account
    /// Your own pet on screen, for your row on the board.
    var myPicture: CGImage?
    @AppStorage("friendsBoard") private var board = Board.weeklyXP
    @State private var typed = ""
    /// The friend whose pets are showing.
    @State var open: UUID?
    @State private var confirming: Confirmation?
    @State private var showBlocked = false

    /// A change worth a second thought.
    enum Confirmation {
        case remove(FriendEntry)
        case block(FriendEntry)
        /// A username, to report.
        case report(String)

        var title: String {
            switch self {
            case .remove(let person): return "Remove \(person.handle) as a friend?"
            case .block(let person): return "Block \(person.handle)?"
            case .report(let name): return "Report @\(name)'s username?"
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            BoardCard(friends: friends, board: $board, myPicture: myPicture) { confirming = .report($0) }
            addCard
            if !friends.incoming.isEmpty || !friends.outgoing.isEmpty {
                requestsCard
            }
            friendsCard
            if !friends.blocked.isEmpty {
                blockedCard
            }
        }
        // While the tab is open: someone saying yes on their Mac shows up
        // here (and on the board) within seconds.
        .task {
            while !Task.isCancelled {
                await friends.poll()
                try? await Task.sleep(for: .seconds(Friends.pollInterval))
            }
        }
        // Friends only: the board of everyone lives on the website.
        .task(id: board) { await friends.loadBoard(board, .friends) }
        .alert(confirming?.title ?? "", isPresented: Binding(get: { confirming != nil },
                                                             set: { if !$0 { confirming = nil } }),
               presenting: confirming) { confirmation in
            switch confirmation {
            case .remove(let person):
                Button("Remove", role: .destructive) { Task { await friends.remove(person.userID) } }
            case .block(let person):
                Button("Block", role: .destructive) { Task { await friends.block(person.userID) } }
            case .report(let name):
                Button("Report") { Task { await friends.report(username: name) } }
            }
            Button("Cancel", role: .cancel) {}
        } message: { confirmation in
            switch confirmation {
            case .remove:
                Text("You'll stop seeing each other's pets. They aren't told.")
            case .block:
                Text("They stop seeing your pets, and their requests won't reach you. They aren't told.")
            case .report:
                Text("For names that are rude, hateful or passing for the Mac Pets team. "
                     + "We'll look at it, and they aren't told who reported it.")
            }
        }
    }

    // MARK: Adding

    private var addCard: some View {
        Card(title: "Add a friend") {
            HStack(spacing: 8) {
                HStack(spacing: 1) {
                    Text("@").foregroundStyle(Theme.inkSoft)
                    TextField("their username", text: $typed)
                        .textFieldStyle(.plain)
                        .focusEffectDisabled()
                        .onSubmit(send)
                }
                .font(Theme.rounded(13, .medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Theme.paper, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.line))
                Button("Send", action: send)
                    .buttonStyle(SoftButtonStyle(prominent: true))
                    .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty || friends.working)
            }
            if let notice = friends.notice {
                Label(notice, systemImage: "checkmark.circle.fill")
                    .font(Theme.rounded(12, .medium))
                    .foregroundStyle(Theme.mint)
            } else if let error = friends.error {
                Label(error, systemImage: "exclamationmark.bubble.fill")
                    .font(Theme.rounded(12, .medium))
                    .foregroundStyle(Theme.alarm)
            } else if let name = account.username {
                Text("You're @\(name).")
                    .font(Theme.rounded(12))
                    .foregroundStyle(Theme.inkSoft)
            }
        }
    }

    private func send() {
        let name = typed
        Task {
            if await friends.add(username: name) { typed = "" }
        }
    }

    // MARK: Requests

    private var requestsCard: some View {
        Card(title: "Requests") {
            ForEach(Array(friends.incoming.enumerated()), id: \.element.id) { index, person in
                if index > 0 { Divider().overlay(Theme.line) }
                PersonRow(person: person, caption: "Wants to be friends") {
                    HStack(spacing: 6) {
                        Button("Not now") { Task { await friends.decline(person.userID) } }
                            .buttonStyle(SoftButtonStyle())
                        Button("Accept") { Task { await friends.accept(person.userID) } }
                            .buttonStyle(SoftButtonStyle(prominent: true))
                    }
                    .disabled(friends.working)
                }
                .contextMenu {
                    if let name = person.username {
                        Button("Report Username…") { confirming = .report(name) }
                    }
                }
            }
            if !friends.incoming.isEmpty && !friends.outgoing.isEmpty {
                Divider().overlay(Theme.line)
            }
            ForEach(Array(friends.outgoing.enumerated()), id: \.element.id) { index, person in
                if index > 0 { Divider().overlay(Theme.line) }
                PersonRow(person: person, caption: asked(person), faded: true) {
                    Button("Take back") { Task { await friends.remove(person.userID) } }
                        .buttonStyle(.plain)
                        .font(Theme.rounded(12, .semibold))
                        .foregroundStyle(Theme.inkSoft)
                        .disabled(friends.working)
                }
            }
        }
    }

    private func asked(_ person: FriendEntry) -> String {
        guard let since = person.since else { return "Waiting for them" }
        return "Asked \(since.formatted(.relative(presentation: .named))), waiting for them"
    }

    // MARK: Friends

    private var friendsCard: some View {
        let list = friends.friends
        return Card(title: list.isEmpty ? "Friends" : "Friends · \(list.count)") {
            if list.isEmpty {
                if !friends.loaded && friends.error == nil {
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity)
                } else {
                    Text("Add someone to see them in your friends list.")
                        .font(Theme.rounded(13)).foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(Array(list.enumerated()), id: \.element.id) { index, person in
                if index > 0 { Divider().overlay(Theme.line) }
                friendRow(person)
            }
        }
    }

    private func friendRow(_ person: FriendEntry) -> some View {
        let isOpen = open == person.userID
        return VStack(alignment: .leading, spacing: 10) {
            PersonRow(person: person, caption: friendsSince(person)) {
                HStack(spacing: 2) {
                    Menu {
                        Button("Remove Friend…") { confirming = .remove(person) }
                        Button("Block…") { confirming = .block(person) }
                        if let name = person.username {
                            Divider()
                            Button("Report Username…") { confirming = .report(name) }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.inkSoft)
                            .frame(width: 26, height: 26)
                            .contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .accessibilityLabel("More for \(person.handle)")
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.inkSoft)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                        .frame(width: 20)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    open = isOpen ? nil : person.userID
                }
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(isOpen ? "Hides their pets" : "Shows their pets")
            .contextMenu {
                Button("Remove Friend…") { confirming = .remove(person) }
                Button("Block…") { confirming = .block(person) }
                if let name = person.username {
                    Divider()
                    Button("Report Username…") { confirming = .report(name) }
                }
            }
            if isOpen {
                FriendPets(friends: friends, friend: person)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func friendsSince(_ person: FriendEntry) -> String {
        guard let since = person.since else { return "Friends" }
        return "Friends since \(since.formatted(.dateTime.day().month(.abbreviated)))"
    }

    // MARK: Blocked

    private var blockedCard: some View {
        Card {
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { showBlocked.toggle() }
            } label: {
                HStack {
                    Text("Blocked · \(friends.blocked.count)")
                        .font(Theme.rounded(13, .semibold))
                        .foregroundStyle(Theme.inkSoft)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.inkSoft)
                        .rotationEffect(.degrees(showBlocked ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if showBlocked {
                ForEach(friends.blocked) { person in
                    PersonRow(person: person, caption: "Can't see your pets or ask you", faded: true) {
                        Button("Unblock") { Task { await friends.unblock(person.userID) } }
                            .buttonStyle(SoftButtonStyle())
                            .disabled(friends.working)
                    }
                }
            }
        }
    }
}

// MARK: The board

/// One leaderboard at a time, picked with two little switches: what it
/// ranks, and among whom.
private struct BoardCard: View {
    @ObservedObject var friends: Friends
    @Binding var board: Board
    var myPicture: CGImage?
    /// Asks to report a username on the board.
    var report: (String) -> Void
    @State private var showAll = false

    /// Rows shown before "Show all".
    static let shortList = 10

    var body: some View {
        Card {
            HStack {
                Segments(selection: $board, options: [(.weeklyXP, "This week"), (.topPet, "Top pets")])
                Spacer(minLength: 8)
            }
            if let rows = friends.rows(board, .friends) {
                list(rows)
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 60)
            }
            Divider().overlay(Theme.line)
            Label(footnote, systemImage: board == .weeklyXP ? "clock" : "crown")
                .font(Theme.rounded(11, .medium))
                .foregroundStyle(Theme.inkSoft)
        }
        .onChange(of: board) { showAll = false }
    }

    @ViewBuilder private func list(_ rows: [BoardRow]) -> some View {
        let shown = showAll ? rows : Self.shortened(rows)
        VStack(spacing: 2) {
            ForEach(Array(shown.enumerated()), id: \.offset) { index, row in
                // A gap where the list jumps down to your own row.
                if !showAll, index == Self.shortList, row.isMe {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.line)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                }
                BoardRowView(row: row, board: board, picture: picture(for: row))
                    .contextMenu {
                        if !row.isMe, let name = row.username {
                            Button("Report Username…") { report(name) }
                        }
                    }
            }
            if rows.count > Self.shortened(rows).count {
                Button(showAll ? "Show fewer" : "Show all \(rows.count)") {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { showAll.toggle() }
                }
                .buttonStyle(.plain)
                .font(Theme.rounded(12, .semibold))
                .foregroundStyle(Theme.berry)
                .padding(.top, 4)
            }
            if rows.allSatisfy(\.isMe) {
                Text("Add friends to fill the leaderboard.")
                    .font(Theme.rounded(12)).foregroundStyle(Theme.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
            }
        }
    }

    /// The top of the board, and your own row if it's further down.
    static func shortened(_ rows: [BoardRow]) -> [BoardRow] {
        var shown = Array(rows.prefix(shortList))
        if !shown.contains(where: \.isMe), let mine = rows.first(where: \.isMe) {
            shown.append(mine)
        }
        return shown
    }

    private var footnote: String {
        switch board {
        case .weeklyXP:
            let reset = Self.nextReset()
            return "Starts over \(reset.formatted(.dateTime.weekday(.wide).hour().minute())), "
                + reset.formatted(.relative(presentation: .named))
        case .topPet:
            return "Each friend's pet with the most XP, ever."
        }
    }

    /// The pet each row has on screen now: yours from here, a friend's
    /// Mochi drawn, a friend's photo pet once its picture has arrived.
    private func picture(for row: BoardRow) -> CGImage? {
        if row.isMe { return myPicture }
        switch row.avatarKind {
        case .default?: return FriendsMochi.image
        case .photo?: return row.avatarPath.flatMap { friends.pictures[$0] ?? nil }
        case nil: return nil
        }
    }

    /// Monday 00:00 UTC, when the week's XP starts again from nothing.
    static func nextReset(after now: Date = Date()) -> Date {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        return utc.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0, second: 0, weekday: 2),
                            matchingPolicy: .nextTime) ?? now
    }
}

private struct BoardRowView: View {
    let row: BoardRow
    let board: Board
    /// Their pet on screen now; their initial until it arrives.
    let picture: CGImage?

    var body: some View {
        HStack(spacing: 10) {
            rank.frame(width: 26)
            if let picture {
                PetAvatar(image: picture)
            } else {
                Avatar(name: row.username)
            }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(row.username ?? (row.isMe ? "you" : "someone"))
                        .font(Theme.rounded(13, .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    if row.isMe {
                        Text("you")
                            .font(Theme.rounded(10, .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Theme.berry, in: Capsule())
                    }
                }
                if board == .topPet, let pet = row.petName {
                    Text(pet)
                        .font(Theme.rounded(11))
                        .foregroundStyle(Theme.inkSoft)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                switch board {
                case .weeklyXP:
                    Text("\(row.xp.formatted()) XP")
                        .font(Theme.rounded(13, .bold).monospacedDigit())
                        .foregroundStyle(row.isMe ? Theme.berry : Theme.ink)
                case .topPet:
                    Text("Lv \(row.level ?? Level(xp: row.xp).number)")
                        .font(Theme.rounded(13, .bold).monospacedDigit())
                        .foregroundStyle(row.isMe ? Theme.berry : Theme.ink)
                    Text("\(row.xp.formatted()) XP")
                        .font(Theme.rounded(10, .medium).monospacedDigit())
                        .foregroundStyle(Theme.inkSoft)
                }
            }
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 8)
        .background(row.isMe ? Theme.wash.opacity(0.8) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var rank: some View {
        switch row.rank {
        case 1?, 2?, 3?:
            Text(["🥇", "🥈", "🥉"][row.rank! - 1]).font(.system(size: 17))
        case let rank?:
            Text("\(rank)")
                .font(Theme.rounded(13, .bold).monospacedDigit())
                .foregroundStyle(Theme.inkSoft)
        case nil:
            Text("–").font(Theme.rounded(13, .bold)).foregroundStyle(Theme.line)
        }
    }
}

/// Two or three choices in a soft capsule, the chosen one lifted out.
private struct Segments<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, title: String)]
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let selected = option.value == selection
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(Theme.rounded(12, .semibold))
                        .foregroundStyle(selected ? Theme.berry : Theme.inkSoft)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background {
                            if selected {
                                Capsule().fill(Theme.surface)
                                    .shadow(color: Color(red: 0.45, green: 0.25, blue: 0.15).opacity(0.14),
                                            radius: 3, y: 1)
                                    .matchedGeometryEffect(id: "pill", in: pill)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.wash.opacity(0.7), in: Capsule())
    }
}

// MARK: People and pets

/// Someone in a list: their initial, their username, a caption, and what
/// you can do about them.
private struct PersonRow<Control: View>: View {
    let person: FriendEntry
    let caption: String
    var faded = false
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: 12) {
            Avatar(name: person.username, size: 30)
                .opacity(faded ? 0.6 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.handle)
                    .font(Theme.rounded(14, .medium))
                    .foregroundStyle(faded ? Theme.inkSoft : Theme.ink)
                    .lineLimit(1)
                Text(caption)
                    .font(Theme.rounded(12))
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            control
        }
    }
}

/// A pet's picture in a peach circle: the pet someone has on screen.
private struct PetAvatar: View {
    let image: CGImage
    var size: CGFloat = 26

    var body: some View {
        Image(decorative: image, scale: 1)
            .resizable().interpolation(.high).scaledToFit()
            .padding(2)
            .frame(width: size, height: size)
            .background(Theme.wash, in: Circle())
            .clipShape(Circle())
    }
}

/// A username's first letter in a peach circle.
private struct Avatar: View {
    let name: String?
    var size: CGFloat = 26

    var body: some View {
        Text(name?.first.map { String($0).uppercased() } ?? "?")
            .font(Theme.rounded(size * 0.45, .bold))
            .foregroundStyle(Theme.berry)
            .frame(width: size, height: size)
            .background(Theme.wash, in: Circle())
            .accessibilityHidden(true)
    }
}

/// A friend's pets, opened under their row: each one's picture, name,
/// level and XP.
private struct FriendPets: View {
    @ObservedObject var friends: Friends
    let friend: FriendEntry

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 10)]

    var body: some View {
        Group {
            if let pets = friends.pets[friend.userID] {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(pets) { pet in
                        FriendPetTile(pet: pet, picture: pet.imagePath.flatMap { friends.pictures[$0] })
                    }
                }
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 60)
            }
        }
        .padding(.leading, 42)
        .task { await friends.loadPets(of: friend.userID) }
    }
}

private struct FriendPetTile: View {
    let pet: ServerPet
    let picture: CGImage?

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.wash)
                if let image = pet.kind == .default ? FriendsMochi.image : picture {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .padding(6)
                } else {
                    Image(systemName: placeholder)
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(Theme.inkSoft.opacity(0.6))
                }
            }
            .frame(height: 72)
            .overlay(alignment: .topLeading) {
                Text("Lv \(pet.level.number)")
                    .font(Theme.rounded(10, .bold).monospacedDigit())
                    .foregroundStyle(Theme.berry)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Theme.surface, in: Capsule())
                    .padding(5)
            }
            VStack(spacing: 0) {
                Text(pet.name)
                    .font(Theme.rounded(12, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                Text("\(pet.xp.formatted()) XP")
                    .font(Theme.rounded(10, .medium).monospacedDigit()).foregroundStyle(Theme.inkSoft)
            }
        }
        .padding(8)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.line))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(pet.name), level \(pet.level.number), \(pet.xp) XP")
    }

    /// While a picture loads, or if it was refused.
    private var placeholder: String {
        switch pet.species {
        case .cat: return "cat.fill"
        case .dog: return "dog.fill"
        case .unknown: return "pawprint.fill"
        }
    }
}

/// Friends' Mochis are drawn here, like ours; drawn once.
private enum FriendsMochi {
    static let image = DefaultPet.image(size: 200)
}

extension FriendEntry {
    /// `@username`, as people are shown.
    var handle: String { username.map { "@\($0)" } ?? "someone" }
}
