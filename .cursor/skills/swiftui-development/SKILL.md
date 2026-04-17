---
name: swiftui-development
description: Comprehensive SwiftUI quick reference for iOS 17+ development — views, layout, navigation, state management, animations, data flow, and architecture patterns. Use when building SwiftUI views, debugging layout issues, choosing state property wrappers, implementing navigation, adding animations, or following MVVM patterns in Swift.
---

# SwiftUI Development (iOS 17+)

## State Management

| Wrapper | Scope | Use When |
|---------|-------|----------|
| `@State` | View-local value | Simple view-private state |
| `@Binding` | Parent → child | Child needs read/write access to parent state |
| `@Observable` (class) | Shared model | Replaces `ObservableObject` in iOS 17+ |
| `@Environment` | Injected dependency | App-wide or subtree-scoped values |
| `@Bindable` | From `@Observable` | Create bindings to `@Observable` properties |
| `@AppStorage` | UserDefaults-backed | Lightweight persisted preferences |
| `@SceneStorage` | Scene restoration | State that survives scene destruction |

### @Observable pattern (iOS 17+)

```swift
@Observable
class ProfileViewModel {
    var username = ""
    var isLoading = false

    func fetchProfile() async {
        isLoading = true
        defer { isLoading = false }
        // async work…
    }
}

struct ProfileView: View {
    @State private var viewModel = ProfileViewModel()

    var body: some View {
        Form {
            TextField("Username", text: $viewModel.username)
        }
        .task { await viewModel.fetchProfile() }
    }
}
```

### Environment injection

```swift
@Observable
class AuthService { var isLoggedIn = false }

// In App:
ContentView().environment(AuthService())

// In any descendant:
@Environment(AuthService.self) private var auth
```

---

## Navigation (NavigationStack)

### Value-based navigation

```swift
@Observable
class Router {
    var path = NavigationPath()
    func navigate(to route: AppRoute) { path.append(route) }
    func popToRoot() { path = NavigationPath() }
}

enum AppRoute: Hashable {
    case detail(id: String)
    case settings
}

struct RootView: View {
    @State private var router = Router()

    var body: some View {
        NavigationStack(path: $router.path) {
            ListView()
                .navigationDestination(for: AppRoute.self) { route in
                    switch route {
                    case .detail(let id): DetailView(id: id)
                    case .settings: SettingsView()
                    }
                }
        }
        .environment(router)
    }
}
```

### Sheets & full-screen covers

```swift
struct ParentView: View {
    @State private var selectedItem: Item?

    var body: some View {
        Button("Show") { selectedItem = Item() }
            .sheet(item: $selectedItem) { item in
                DetailSheet(item: item)
            }
    }
}
```

---

## Layout

### Common stacks

```swift
VStack(alignment: .leading, spacing: 12) { /* vertical */ }
HStack(spacing: 8) { /* horizontal */ }
ZStack(alignment: .topTrailing) { /* overlay */ }
```

### LazyStacks & Grids

```swift
ScrollView {
    LazyVStack(spacing: 12, pinnedViews: [.sectionHeaders]) {
        ForEach(items) { item in
            ItemRow(item: item)
        }
    }
}

let columns = [GridItem(.adaptive(minimum: 150), spacing: 16)]
LazyVGrid(columns: columns, spacing: 16) {
    ForEach(items) { item in CardView(item: item) }
}
```

### GeometryReader (use sparingly)

```swift
GeometryReader { proxy in
    Color.blue
        .frame(width: proxy.size.width * 0.5)
}
```

### ViewThatFits (iOS 16+)

```swift
ViewThatFits(in: .horizontal) {
    HStack { labels }
    VStack { labels }
}
```

---

## Custom Views & Modifiers

### Reusable view

```swift
struct CardView<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }
    var body: some View {
        content
            .padding()
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
```

### Custom ViewModifier

```swift
struct ShimmerModifier: ViewModifier {
    let isActive: Bool
    func body(content: Content) -> some View {
        content.redacted(reason: isActive ? .placeholder : [])
    }
}

extension View {
    func shimmer(_ isActive: Bool) -> some View {
        modifier(ShimmerModifier(isActive: isActive))
    }
}
```

---

## Animations & Transitions

### Implicit animation

```swift
.animation(.spring(duration: 0.4, bounce: 0.3), value: isExpanded)
```

### Explicit animation

```swift
withAnimation(.easeInOut(duration: 0.3)) {
    showDetail.toggle()
}
```

### Phase animator (iOS 17+)

```swift
PhaseAnimator([false, true]) { phase in
    Image(systemName: "star.fill")
        .scaleEffect(phase ? 1.2 : 1.0)
        .opacity(phase ? 1 : 0.6)
}
```

### Keyframe animator (iOS 17+)

```swift
KeyframeAnimator(initialValue: AnimationValues()) { values in
    Circle().offset(y: values.yOffset)
} keyframes: { _ in
    KeyframeTrack(\.yOffset) {
        SpringKeyframe(-50, duration: 0.3)
        SpringKeyframe(0, duration: 0.3)
    }
}
```

### Custom transitions

```swift
.transition(.asymmetric(
    insertion: .move(edge: .trailing).combined(with: .opacity),
    removal: .move(edge: .leading).combined(with: .opacity)
))
```

---

## Data Flow & Networking

### async/await pattern

```swift
struct ContentView: View {
    @State private var items: [Item] = []
    @State private var error: Error?

    var body: some View {
        List(items) { ItemRow(item: $0) }
            .overlay { if items.isEmpty { ContentUnavailableView.search } }
            .task { await loadItems() }
    }

    private func loadItems() async {
        do {
            items = try await APIClient.shared.fetchItems()
        } catch {
            self.error = error
        }
    }
}
```

### Simple network client

```swift
actor APIClient {
    static let shared = APIClient()
    private let decoder = JSONDecoder()
    private let session = URLSession.shared

    func fetch<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        let (data, response) = try await session.data(for: endpoint.request)
        guard let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            throw APIError.invalidResponse
        }
        return try decoder.decode(T.self, from: data)
    }
}
```

---

## Architecture (MVVM)

### Recommended project structure

```
Features/
  Profile/
    ProfileView.swift
    ProfileViewModel.swift
    ProfileModels.swift
Core/
  Networking/
    APIClient.swift
    Endpoints.swift
  Persistence/
    SwiftDataModels.swift
UI/
  Components/
    CardView.swift
    LoadingView.swift
  Modifiers/
    ShimmerModifier.swift
Resources/
  Assets.xcassets
  Localizable.xcatalog
```

### MVVM contract

```swift
// Model
struct User: Codable, Identifiable {
    let id: UUID
    var name: String
    var email: String
}

// ViewModel
@Observable
class UserListViewModel {
    private(set) var users: [User] = []
    var isLoading = false
    private let api: APIClient

    init(api: APIClient = .shared) { self.api = api }

    func fetchUsers() async {
        isLoading = true
        defer { isLoading = false }
        do { users = try await api.fetch(.users) }
        catch { /* handle */ }
    }
}

// View
struct UserListView: View {
    @State private var viewModel = UserListViewModel()

    var body: some View {
        List(viewModel.users) { user in
            Text(user.name)
        }
        .overlay { if viewModel.isLoading { ProgressView() } }
        .task { await viewModel.fetchUsers() }
    }
}
```

---

## SwiftData (iOS 17+)

```swift
@Model
class Task {
    var title: String
    var isComplete: Bool
    var createdAt: Date

    init(title: String, isComplete: Bool = false) {
        self.title = title
        self.isComplete = isComplete
        self.createdAt = .now
    }
}

// In App:
.modelContainer(for: Task.self)

// In View:
@Query(sort: \Task.createdAt, order: .reverse) private var tasks: [Task]
@Environment(\.modelContext) private var context

func addTask(_ title: String) {
    context.insert(Task(title: title))
}
```

---

## Common Recipes

| Task | Pattern |
|------|---------|
| Pull-to-refresh | `.refreshable { await reload() }` |
| Search | `.searchable(text: $query)` |
| Toolbar items | `.toolbar { ToolbarItem(placement:) { } }` |
| Alert | `.alert(title, isPresented: $show) { actions } message: { }` |
| Confirmation dialog | `.confirmationDialog(title, isPresented: $show) { actions }` |
| Share sheet | `ShareLink(item: url)` |
| Async image | `AsyncImage(url:) { phase in switch phase { ... } }` |
| Scroll position | `ScrollView { }.scrollPosition(id: $selectedID)` |
| SF Symbol | `Image(systemName: "star.fill")` |
| Sensory feedback | `.sensoryFeedback(.impact, trigger: value)` |
| Content margins | `.contentMargins(.horizontal, 16)` |

---

## Performance Tips

- Use `@State` for view-local data; avoid unnecessary `@Observable` classes.
- Prefer `LazyVStack`/`LazyHStack` inside `ScrollView` for large lists.
- Use `.task(id:)` to cancel/restart async work when inputs change.
- Mark `@Observable` properties that don't need tracking with `@ObservationIgnored`.
- Use `EquatableView` or custom `Equatable` conformance to skip unnecessary diffs.
- Profile with Instruments "SwiftUI" template to find redundant body evaluations.

---

## Additional Resources

For extended API patterns, snippets, and less common modifiers, see [reference.md](reference.md).
