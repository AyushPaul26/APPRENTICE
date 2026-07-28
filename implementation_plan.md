# Apprentice AI — Implementation Plan

> **Teach Once. Use Forever.**
> A premium Flutter application where users teach their phone by demonstrating workflows, and Gemma 4 creates reusable "Abilities" that evolve over time.

---

## Design Philosophy

This is not a chatbot. This is not an automation tool. This is an **apprentice** — a phone that learns from its owner. Every pixel, every animation, every interaction must reinforce: *"The phone learns from me."*

The design language draws from **Apple VisionOS × Nothing OS × Arc Browser × Linear** — glassmorphism, floating depth, liquid motion, and typographic clarity on an almost-black canvas.

---

## Project Structure

```
apprentice_ai/
├── lib/
│   ├── main.dart                          # App entry point
│   ├── app.dart                           # MaterialApp + GoRouter setup
│   │
│   ├── core/                              # Shared foundation
│   │   ├── theme/
│   │   │   ├── app_theme.dart             # ThemeData factory
│   │   │   ├── app_colors.dart            # Color palette & semantic tokens
│   │   │   ├── app_typography.dart         # Type scale (Inter/SF Pro)
│   │   │   ├── app_spacing.dart           # Spacing scale (4px grid)
│   │   │   ├── app_radius.dart            # Corner radius tokens
│   │   │   ├── app_shadows.dart           # Elevation & glow tokens
│   │   │   └── app_durations.dart         # Animation timing tokens
│   │   │
│   │   ├── widgets/                       # Reusable design system components
│   │   │   ├── glass_container.dart       # Frosted glass card (core primitive)
│   │   │   ├── glass_button.dart          # Translucent tappable button
│   │   │   ├── glass_icon_button.dart     # Circular glass icon button
│   │   │   ├── glass_card.dart            # Structured glass card with slots
│   │   │   ├── glass_nav_bar.dart         # Floating bottom navigation
│   │   │   ├── glass_app_bar.dart         # Translucent top bar
│   │   │   ├── glass_floating_panel.dart  # Modal floating panel
│   │   │   ├── animated_gradient_bg.dart  # Slowly animated background
│   │   │   ├── shimmer_text.dart          # Subtle text shimmer effect
│   │   │   ├── pulse_dot.dart             # Alive status indicator
│   │   │   ├── confidence_ring.dart       # Circular confidence indicator
│   │   │   ├── ability_card.dart          # Ability display card
│   │   │   └── section_header.dart        # Titled section with optional action
│   │   │
│   │   ├── animations/
│   │   │   ├── spring_curves.dart         # Custom spring curves
│   │   │   ├── fade_slide_transition.dart # Fade + slide page transition
│   │   │   └── staggered_list.dart        # Staggered list animation
│   │   │
│   │   ├── routing/
│   │   │   ├── app_router.dart            # GoRouter configuration
│   │   │   └── route_names.dart           # Named route constants
│   │   │
│   │   ├── providers/
│   │   │   └── core_providers.dart        # Shared Riverpod providers
│   │   │
│   │   └── extensions/
│   │       └── context_extensions.dart    # BuildContext convenience getters
│   │
│   ├── features/                          # Feature-first modules
│   │   ├── home/
│   │   │   ├── presentation/
│   │   │   │   ├── home_screen.dart
│   │   │   │   └── widgets/
│   │   │   │       ├── greeting_header.dart
│   │   │   │       ├── recent_abilities_section.dart
│   │   │   │       ├── learning_progress_card.dart
│   │   │   │       ├── recent_activity_feed.dart
│   │   │   │       └── new_ability_fab.dart
│   │   │   └── providers/
│   │   │       └── home_providers.dart
│   │   │
│   │   ├── teach/
│   │   │   ├── presentation/
│   │   │   │   ├── teach_screen.dart
│   │   │   │   └── widgets/
│   │   │   │       ├── record_button.dart
│   │   │   │       ├── teaching_timeline.dart
│   │   │   │       └── teaching_status_bar.dart
│   │   │   └── providers/
│   │   │       └── teach_providers.dart
│   │   │
│   │   ├── abilities/
│   │   │   ├── domain/
│   │   │   │   └── models/
│   │   │   │       └── ability.dart
│   │   │   ├── presentation/
│   │   │   │   ├── abilities_screen.dart
│   │   │   │   └── widgets/
│   │   │   │       └── ability_list_item.dart
│   │   │   └── providers/
│   │   │       └── abilities_providers.dart
│   │   │
│   │   ├── profile/
│   │   │   ├── presentation/
│   │   │   │   └── profile_screen.dart
│   │   │   └── providers/
│   │   │       └── profile_providers.dart
│   │   │
│   │   └── settings/
│   │       ├── presentation/
│   │       │   ├── settings_screen.dart
│   │       │   └── widgets/
│   │       │       ├── settings_section.dart
│   │       │       └── settings_tile.dart
│   │       └── providers/
│   │           └── settings_providers.dart
│   │
│   └── ai/                                # AI layer (interfaces only)
│       ├── engine/
│       │   ├── gemma_engine.dart           # Abstract Gemma interface
│       │   ├── ability_engine.dart         # Ability creation/management
│       │   ├── workflow_parser.dart        # Demo → structured workflow
│       │   ├── skill_memory.dart           # Persistent learning store
│       │   ├── execution_engine.dart       # Ability replay engine
│       │   └── embedding_engine.dart       # Semantic embedding interface
│       └── models/
│           ├── workflow_step.dart          # Workflow step model
│           ├── teaching_session.dart       # Recording session model
│           └── execution_result.dart       # Execution result model
│
├── pubspec.yaml
└── analysis_options.yaml
```

---

## Design Tokens

### Color System (Dark Mode First)

| Token | Value | Usage |
|---|---|---|
| `background` | `#0A0A0F` | App canvas |
| `surface` | `#12121A` | Elevated surfaces |
| `surfaceGlass` | `rgba(255,255,255,0.06)` | Glass card fill |
| `glassBorder` | `rgba(255,255,255,0.10)` | Glass border |
| `glassGlow` | `rgba(100,200,255,0.05)` | Subtle card glow |
| `accent` | `#00D4FF` | Electric cyan accent |
| `accentSoft` | `#0A84FF` | Blue accent variant |
| `textPrimary` | `#F5F5F7` | Primary text |
| `textSecondary` | `rgba(255,255,255,0.60)` | Secondary text |
| `textTertiary` | `rgba(255,255,255,0.35)` | Tertiary/disabled text |
| `success` | `#30D158` | Positive state |
| `warning` | `#FFD60A` | Caution state |
| `error` | `#FF453A` | Error state |

### Typography (Inter font family)

| Style | Size | Weight | Letter Spacing |
|---|---|---|---|
| `displayLarge` | 34 | w700 | -0.5 |
| `displayMedium` | 28 | w600 | -0.3 |
| `headlineMedium` | 22 | w600 | -0.2 |
| `titleLarge` | 20 | w600 | 0 |
| `titleMedium` | 16 | w500 | 0.1 |
| `bodyLarge` | 16 | w400 | 0.15 |
| `bodyMedium` | 14 | w400 | 0.2 |
| `labelLarge` | 14 | w500 | 0.1 |
| `labelSmall` | 11 | w500 | 0.5 |

### Spacing (4px Grid)

`4, 8, 12, 16, 20, 24, 32, 40, 48, 64, 80`

### Radius

| Token | Value |
|---|---|
| `sm` | 12 |
| `md` | 16 |
| `lg` | 24 |
| `xl` | 32 |
| `full` | 100 |

### Durations

| Token | Value | Curve |
|---|---|---|
| `fast` | 200ms | easeOut |
| `medium` | 350ms | easeInOut |
| `slow` | 500ms | spring(damping: 0.8) |
| `glacial` | 800ms | spring(damping: 0.7) |
| `ambient` | 8000ms | linear (looping) |

---

## Key Design Decisions

### 1. Glass Container Primitive

Every card, panel, and surface in the app derives from `GlassContainer` — a single widget that encapsulates:
- `ClipRRect` with configurable radius
- `BackdropFilter` with gaussian blur (σ = 20)
- Semi-transparent fill with thin border
- Optional glow effect via outer shadow
- Optional gradient overlay

This ensures visual consistency across the entire app.

### 2. Animated Gradient Background

The app background is a slowly morphing gradient (8s loop) using two–three color stops that orbit on a `TweenAnimationBuilder`. This creates the "alive" feeling without being distracting.

### 3. Navigation

A floating `GlassNavBar` pinned to the bottom with 4 destinations:
- Home (sparkle icon)
- Teach (circle-record icon)  
- Abilities (grid icon)
- Settings (gear icon)

The nav bar itself is a glass container with blur, floating 16px from the bottom with horizontal margin.

### 4. Page Transitions

Custom `FadeSlideTransition` — pages fade in while sliding up 24px with a spring curve. This replaces the default Material page transition.

### 5. AI Layer Contracts

All AI interfaces are defined as abstract Dart classes with typed method signatures and return types. They accept and return domain models (not raw strings). This means when Gemma 4 integration begins, the team plugs in concrete implementations without touching any UI code.

---

## Dependencies

```yaml
dependencies:
  flutter:
    sdk: flutter
  flutter_riverpod: ^2.6.1
  riverpod_annotation: ^2.6.1
  go_router: ^14.8.1
  google_fonts: ^6.2.1
  flutter_animate: ^4.5.2
  lucide_icons: ^0.0.1    # or iconsax_flutter

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^5.0.0
  riverpod_generator: ^2.6.3
  build_runner: ^2.4.15
```

> [!NOTE]
> `flutter_animate` provides declarative animation chaining (fade, slide, scale, shimmer) which dramatically reduces animation boilerplate while producing production-quality motion.

---

## Proposed Changes

### Phase 1: Project Scaffolding
- Create Flutter project with `flutter create`
- Configure `pubspec.yaml` with dependencies
- Set up `analysis_options.yaml`

### Phase 2: Core Design System
- All files under `lib/core/theme/` — color, typography, spacing, radius, shadow, duration tokens
- All files under `lib/core/widgets/` — glass primitives, buttons, cards, nav bar, backgrounds
- All files under `lib/core/animations/` — spring curves, transitions, staggered list

### Phase 3: Routing & App Shell
- `lib/core/routing/` — GoRouter with shell route for bottom nav
- `lib/app.dart` — Root widget with theme and router
- `lib/main.dart` — Entry point with ProviderScope

### Phase 4: Feature Screens
- Home screen with greeting, recent abilities, progress, activity
- Teach screen with record button and timeline
- Abilities screen with glass cards grid
- Settings screen with premium toggle tiles
- Profile screen (minimal)

### Phase 5: AI Layer Interfaces
- Abstract classes for all six engines
- Domain models for workflows, sessions, results

---

## Verification Plan

### Automated
```bash
flutter analyze
flutter test
```

### Manual
- Launch on Android emulator or device
- Verify all 4 tabs navigate correctly
- Verify glass effects render with blur
- Verify animated gradient background loops smoothly
- Verify spring animations on page transitions
- Verify settings toggles function
- Verify ability cards render with all fields

---

## Open Questions

> [!IMPORTANT]
> **1. Icon Package Preference**
> I plan to use **Lucide Icons** (clean, minimal line icons similar to Linear/Arc). Alternatively I can use `iconsax_flutter` or `hugeicons`. Do you have a preference?

> [!IMPORTANT]
> **2. Profile Screen Scope**
> The spec mentions a Profile tab but doesn't detail its contents. I'll create a minimal profile screen with avatar, name, stats (abilities taught, total runs). Is that sufficient, or do you want more detail?

> [!IMPORTANT]
> **3. State Persistence**
> For the mock abilities and settings state, should I use in-memory state only (simplest, resets on restart), or wire up `shared_preferences` / `hive` so state persists across sessions?

> [!IMPORTANT]
> **4. Target Platform**
> Should I optimize for Android only, or also set up iOS configuration? This affects status bar styling, haptics, and platform-specific glass effects.
