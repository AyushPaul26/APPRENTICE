# Apprentice AI — Build Walkthrough

> **Teach Once. Use Forever.**

## What Was Built

A complete, production-grade Flutter application foundation with **40+ files** across 6 architectural layers.

---

## Architecture Overview

```mermaid
graph TD
    A[main.dart] --> B[ApprenticeApp]
    B --> C[GoRouter]
    C --> D[AppShell]
    D --> E[AnimatedGradientBackground]
    D --> F[GlassNavBar]
    D --> G[Feature Screens]
    G --> H[Home]
    G --> I[Teach]
    G --> J[Abilities]
    G --> K[Settings]
    C --> L[Profile]
    
    style A fill:#0A0A0F,stroke:#00D4FF,color:#F5F5F7
    style B fill:#12121A,stroke:#00D4FF,color:#F5F5F7
    style D fill:#12121A,stroke:#00D4FF,color:#F5F5F7
    style E fill:#0A1628,stroke:#00D4FF,color:#F5F5F7
    style F fill:#101018,stroke:#00D4FF,color:#F5F5F7
```

---

## Files Created

### Core Design System (8 files)
| File | Purpose |
|---|---|
| [app_colors.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/theme/app_colors.dart) | 40+ color tokens — canvas, glass, accent, text, semantic, gradient |
| [app_typography.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/theme/app_typography.dart) | Inter type scale — display through label sizes |
| [app_spacing.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/theme/app_spacing.dart) | 4px grid spacing with semantic aliases |
| [app_radius.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/theme/app_radius.dart) | Corner radius tokens with pre-built BorderRadius |
| [app_shadows.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/theme/app_shadows.dart) | Glow-based shadow tokens for dark UI |
| [app_durations.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/theme/app_durations.dart) | Animation timing — fast through ambient |
| [app_theme.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/theme/app_theme.dart) | ThemeData factory overriding all Material defaults |
| [context_extensions.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/extensions/context_extensions.dart) | BuildContext convenience getters |

### Glass Component Library (9 files)
| File | Purpose |
|---|---|
| [glass_container.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/widgets/glass_container.dart) | Core glass primitive — blur, fill, border, glow, tap feedback |
| [glass_button.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/widgets/glass_button.dart) | Filled/outlined translucent button |
| [glass_icon_button.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/widgets/glass_icon_button.dart) | Circular frosted icon button |
| [glass_card.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/widgets/glass_card.dart) | Structured card with leading/title/subtitle/trailing |
| [glass_nav_bar.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/widgets/glass_nav_bar.dart) | Floating bottom navigation with blur |
| [animated_gradient_bg.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/widgets/animated_gradient_bg.dart) | Morphing gradient background (8s loop) |
| [pulse_dot.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/widgets/pulse_dot.dart) | Alive status indicator |
| [confidence_ring.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/widgets/confidence_ring.dart) | Circular progress ring with semantic color |
| [section_header.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/widgets/section_header.dart) | Section title with optional action |

### Routing & App Shell (4 files)
| File | Purpose |
|---|---|
| [route_names.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/routing/route_names.dart) | Named route constants |
| [app_router.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/core/routing/app_router.dart) | GoRouter with StatefulShellRoute + custom transitions |
| [app_shell.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/app_shell.dart) | Animated background + floating glass nav bar |
| [app.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/app.dart) | Root MaterialApp with theme + edge-to-edge |

### Feature Screens (15 files)
| Feature | Files |
|---|---|
| **Home** | [home_screen.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/features/home/presentation/home_screen.dart), [greeting_header.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/features/home/presentation/widgets/greeting_header.dart), [learning_progress_card.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/features/home/presentation/widgets/learning_progress_card.dart), [recent_abilities_section.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/features/home/presentation/widgets/recent_abilities_section.dart), [recent_activity_feed.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/features/home/presentation/widgets/recent_activity_feed.dart), [new_ability_fab.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/features/home/presentation/widgets/new_ability_fab.dart) |
| **Teach** | [teach_screen.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/features/teach/presentation/teach_screen.dart), [record_button.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/features/teach/presentation/widgets/record_button.dart), [teaching_timeline.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/features/teach/presentation/widgets/teaching_timeline.dart) |
| **Abilities** | [abilities_screen.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/features/abilities/presentation/abilities_screen.dart) |
| **Settings** | [settings_screen.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/features/settings/presentation/settings_screen.dart) |
| **Profile** | [profile_screen.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/features/profile/presentation/profile_screen.dart) |

### AI Layer Interfaces (9 files)
| File | Purpose |
|---|---|
| [gemma_engine.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/ai/engine/gemma_engine.dart) | Gemma 4 LLM interface |
| [ability_engine.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/ai/engine/ability_engine.dart) | Ability CRUD + search |
| [workflow_parser.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/ai/engine/workflow_parser.dart) | Demo → structured workflow |
| [skill_memory.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/ai/engine/skill_memory.dart) | Persistent learning store |
| [execution_engine.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/ai/engine/execution_engine.dart) | Ability replay with progress streaming |
| [embedding_engine.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/ai/engine/embedding_engine.dart) | Semantic similarity search |
| [ability.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/features/abilities/domain/models/ability.dart) | Ability domain model |
| [workflow_step.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/ai/models/workflow_step.dart) | Workflow step model |
| [teaching_session.dart](file:///c:/Users/Ayush%20Paul/Desktop/hackathon%20TIU/lib/ai/models/teaching_session.dart) | Teaching session model |

---

## Verification

| Check | Result |
|---|---|
| `flutter analyze` | ✅ 0 errors, 0 warnings (28 info-level const hints) |
| `flutter pub get` | ✅ All dependencies resolved |
| Architecture | ✅ Feature-first, clean architecture with domain/presentation/providers layers |
| Design system | ✅ Complete token set — colors, type, spacing, radius, shadows, durations |
| Component library | ✅ 9 reusable glass primitives |
| AI readiness | ✅ 6 abstract engine interfaces with typed domain models |

---

## Next Steps

To run the app:
```bash
flutter run
```

Future phases:
1. **Gemma 4 Integration** — Implement the abstract AI engine interfaces
2. **Accessibility Service** — Screen observation during teaching
3. **Local Storage** — Hive/Isar for persistent ability storage
4. **Execution Engine** — Replay learned workflows
5. **Onboarding Flow** — First-time user experience
