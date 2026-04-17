# SwiftUI Extended Reference (iOS 17+)

## Container Views

### ContentUnavailableView

```swift
ContentUnavailableView {
    Label("No Results", systemImage: "magnifyingglass")
} description: {
    Text("Try a different search term.")
} actions: {
    Button("Reset") { query = "" }
}
```

### Inspector

```swift
.inspector(isPresented: $showInspector) {
    InspectorContent()
        .inspectorColumnWidth(min: 200, ideal: 300, max: 400)
}
```

### GroupBox

```swift
GroupBox("Settings") {
    Toggle("Notifications", isOn: $notificationsOn)
    Toggle("Dark Mode", isOn: $darkMode)
}
```

---

## Advanced List Patterns

### Swipe actions

```swift
List {
    ForEach(items) { item in
        ItemRow(item: item)
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button(role: .destructive) { delete(item) } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
            .swipeActions(edge: .leading) {
                Button { pin(item) } label: {
                    Label("Pin", systemImage: "pin")
                }.tint(.yellow)
            }
    }
}
```

### Section with disclosure

```swift
List {
    Section("Active", isExpanded: $isActiveExpanded) {
        ForEach(activeItems) { ItemRow(item: $0) }
    }
}
```

### Custom list row background

```swift
.listRowBackground(Color.clear)
.listRowSeparator(.hidden)
.listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
```

---

## Advanced Navigation

### Tab-based navigation (iOS 18+)

```swift
TabView {
    Tab("Home", systemImage: "house") { HomeView() }
    Tab("Search", systemImage: "magnifyingglass") { SearchView() }
    Tab("Profile", systemImage: "person") { ProfileView() }
}
```

### Deep linking

```swift
struct AppView: View {
    @State private var router = Router()

    var body: some View {
        NavigationStack(path: $router.path) {
            HomeView()
                .navigationDestination(for: AppRoute.self) { route in
                    destinationView(for: route)
                }
        }
        .onOpenURL { url in
            router.handle(url)
        }
    }
}
```

---

## Advanced Animations

### matchedGeometryEffect

```swift
@Namespace private var heroAnimation

// In source view:
Image(item.image)
    .matchedGeometryEffect(id: item.id, in: heroAnimation)

// In destination view:
Image(item.image)
    .matchedGeometryEffect(id: item.id, in: heroAnimation)
```

### Custom spring presets

```swift
.spring(duration: 0.5, bounce: 0.2)    // subtle
.spring(duration: 0.4, bounce: 0.4)    // playful
.spring(duration: 0.3, bounce: 0.0)    // no bounce (critically damped)
.snappy(duration: 0.3)                 // fast, minimal overshoot
.bouncy(duration: 0.5)                 // visible bounce
```

### Animated symbol effects (iOS 17+)

```swift
Image(systemName: "wifi")
    .symbolEffect(.variableColor.iterative, isActive: isConnecting)

Image(systemName: "bell")
    .symbolEffect(.bounce, value: notificationCount)
```

---

## Gestures

### DragGesture

```swift
@State private var offset = CGSize.zero

content
    .offset(offset)
    .gesture(
        DragGesture()
            .onChanged { offset = $0.translation }
            .onEnded { _ in
                withAnimation(.spring) { offset = .zero }
            }
    )
```

### Simultaneous & sequenced gestures

```swift
let longPressAndDrag = LongPressGesture(minimumDuration: 0.5)
    .sequenced(before: DragGesture())
    .onEnded { value in
        switch value {
        case .second(true, let drag):
            // long press succeeded, drag ended
        default: break
        }
    }
```

---

## Accessibility

```swift
Text("4.5 stars")
    .accessibilityLabel("Rating: 4.5 out of 5 stars")

Button { } label: { Image(systemName: "plus") }
    .accessibilityLabel("Add item")
    .accessibilityHint("Adds a new item to your list")

VStack {
    Image("product")
    Text("Product Name")
}
.accessibilityElement(children: .combine)
```

---

## TextField & Forms

### Styled TextField

```swift
TextField("Email", text: $email)
    .textFieldStyle(.roundedBorder)
    .textContentType(.emailAddress)
    .keyboardType(.emailAddress)
    .autocorrectionDisabled()
    .textInputAutocapitalization(.never)
    .submitLabel(.next)
    .onSubmit { focusedField = .password }
```

### Focus management

```swift
enum Field: Hashable { case email, password }
@FocusState private var focusedField: Field?

TextField("Email", text: $email)
    .focused($focusedField, equals: .email)
SecureField("Password", text: $password)
    .focused($focusedField, equals: .password)
```

---

## Custom Shapes & Drawing

```swift
struct RoundedCorner: Shape {
    var radius: CGFloat
    var corners: UIRectCorner

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(path.cgPath)
    }
}

// Usage:
.clipShape(RoundedCorner(radius: 16, corners: [.topLeft, .topRight]))
```

### Canvas (high-performance drawing)

```swift
Canvas { context, size in
    let rect = CGRect(origin: .zero, size: size)
    context.fill(Path(ellipseIn: rect), with: .color(.blue))
    context.draw(Text("Hello"), at: CGPoint(x: size.width/2, y: size.height/2))
}
.frame(width: 200, height: 200)
```

---

## Combine Interop

### Debounced search

```swift
@Observable
class SearchViewModel {
    var query = "" {
        didSet { querySubject.send(query) }
    }
    private(set) var results: [Item] = []
    private let querySubject = PassthroughSubject<String, Never>()
    private var cancellables = Set<AnyCancellable>()

    init() {
        querySubject
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] query in
                Task { await self?.search(query) }
            }
            .store(in: &cancellables)
    }

    private func search(_ query: String) async { /* ... */ }
}
```

---

## Testing Patterns

### ViewInspector-style unit test

```swift
@Test func viewModelFetchesUsers() async {
    let vm = UserListViewModel(api: MockAPIClient())
    await vm.fetchUsers()
    #expect(vm.users.count == 3)
    #expect(!vm.isLoading)
}
```

### Preview with mock data

```swift
#Preview {
    UserListView()
        .environment(MockAuthService())
        .modelContainer(previewContainer)
}
```

---

## Dark Mode & Theming

```swift
@Environment(\.colorScheme) private var colorScheme

Color(colorScheme == .dark ? .systemGray6 : .systemBackground)

// Prefer semantic colors:
.foregroundStyle(.primary)
.foregroundStyle(.secondary)
.background(.thinMaterial)
.background(.regularMaterial)
```

---

## Useful Modifiers Reference

| Modifier | Purpose |
|----------|---------|
| `.task { }` | Run async work when view appears |
| `.task(id:) { }` | Re-run async work when id changes |
| `.onChange(of:) { old, new in }` | React to value changes |
| `.onAppear { }` | Synchronous work on appear |
| `.disabled(condition)` | Disable interaction |
| `.redacted(reason: .placeholder)` | Skeleton loading |
| `.containerRelativeFrame(.horizontal)` | Size relative to container |
| `.scrollTargetBehavior(.paging)` | Paging scroll behavior |
| `.scrollIndicators(.hidden)` | Hide scroll indicators |
| `.defaultScrollAnchor(.bottom)` | Chat-style scroll anchor |
| `.safeAreaInset(edge:) { }` | Content in safe area |
| `.overlay(alignment:) { }` | Overlay content |
| `.background(alignment:) { }` | Background content |
| `.compositingGroup()` | Group for effects |
| `.drawingGroup()` | GPU-accelerated rendering |
| `.allowsHitTesting(false)` | Pass through touches |
