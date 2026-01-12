# Analysis: Bluesky Support for Harbour-Tooter

## Executive Summary

After thorough analysis, **building a separate Bluesky app** is recommended over a dual-platform approach. While ~35% of UI components can be reused as patterns/templates, the ~40% feature divergence between platforms and high abstraction overhead make a unified app impractical.

**Recommendation: Create a new `harbour-skies` (or similar) app using harbour-tooter as a template.**

**MVP Effort Estimate: ~70 hours**

---

## Decision: Separate App vs. Dual-Platform

### Option Comparison

| Factor | Separate App | Dual-Platform App |
|--------|--------------|-------------------|
| Initial dev time | 60-80h | 100-130h |
| Long-term maintenance | 2x components, 1x effort each | 1x components, 2x testing |
| Feature flexibility | Full platform optimization | Lowest common denominator |
| Code complexity | Simple, focused | Abstraction layers throughout |
| User experience | Optimized per platform | Compromise for both audiences |
| Future platforms | Copy pattern | Extend abstraction |

### Why Separate App Wins

1. **Feature Divergence is Too High (~40%)**
   - Mastodon-only: Local/Federated timelines, bookmarks, polls, CW, visibility, edit
   - Bluesky-only: Custom feeds, starter packs, algorithmic feeds, labels
   - A dual app constantly hides/shows features, complex conditional UI

2. **The "35% Reusable" Figure is Misleading**
   - Actually reusable components (MediaBlock, ProfileImage, Silica patterns) are small
   - They don't change often once written
   - Easy to copy and adapt rather than share at runtime

3. **Abstraction Tax is High**
   - Every new feature requires: Is this platform-specific? How to abstract? Test both platforms
   - Dual-platform bugs are harder to isolate

4. **User Expectations Differ**
   - Mastodon users expect: CW, visibility options, local timeline, edit posts
   - Bluesky users expect: Custom feeds, algorithms, starter packs
   - One app feels like compromise to both audiences

---

## Current Architecture Assessment

### Coupling Level: HIGH (7/10)

| Layer | Coupling | Reusability |
|-------|----------|-------------|
| HTTP Client (Mastodon.js) | Medium | 60% - Generic XMLHttpRequest patterns |
| Data Parsing (Worker.js) | Very High | 20% - Deeply Mastodon-specific |
| UI Components | High | 50% - Field names hardcoded throughout |
| Authentication | Medium | 40% - OAuth patterns similar but different flows |

### Files with Highest Mastodon Coupling

1. **`qml/lib/Worker.js`** (~950 lines) - CRITICAL
   - `parseToot()` maps Mastodon JSON directly to QML properties
   - `parseNotification()` hardcodes Mastodon notification types
   - All field names like `status_reblogged`, `account_acct` are Mastodon-specific

2. **`qml/pages/components/VisualContainer.qml`** (~880 lines) - CRITICAL
   - 100+ hardcoded field references (`status_*`, `account_*`, `reblog_*`)
   - UI text: "Boost", "Favourite", "Reblog" terminology
   - Conditional logic tied to Mastodon notification types

3. **`qml/lib/Mastodon.js`** (~354 lines) - MEDIUM
   - Hardcoded `/api/v1/` base path
   - Bearer token auth pattern (reusable)
   - HTTP methods are generic (reusable)

4. **`qml/pages/MainPage.qml`** (~300+ lines) - HIGH
   - Timeline types hardcoded: Home, Local, Federated, Bookmarks, Trending
   - Endpoints like `timelines/home`, `timelines/public?local=true`

---

## Key API Differences: Mastodon vs Bluesky

| Aspect | Mastodon | Bluesky |
|--------|----------|---------|
| **Protocol** | REST `/api/v1/*` | XRPC `/xrpc/app.bsky.*` |
| **Auth** | OAuth 2.0 Bearer token | App passwords + JWT (accessJwt/refreshJwt) |
| **Identity** | `@user@instance` | DID + handle (portable) |
| **Post format** | HTML content | Plain text + facets (structured rich text) |
| **Post limit** | ~500 chars (configurable) | 300 graphemes |
| **Visibility** | public/unlisted/private/direct | Public only (app-level filtering) |
| **Likes** | `POST /statuses/:id/favourite` | `createRecord` with `app.bsky.feed.like` |
| **Reposts** | `POST /statuses/:id/reblog` | `createRecord` with `app.bsky.feed.repost` |
| **Timeline** | `GET /timelines/home` | `GET /xrpc/app.bsky.feed.getTimeline` |
| **Notifications** | Types: mention, reblog, favourite, follow | Reasons: like, repost, reply, follow, quote, mention |
| **Pagination** | `max_id` / `since_id` numeric IDs | Cursor-based strings |

### Data Structure Mapping

```
Mastodon Status          →  Bluesky Post
─────────────────────────────────────────
id                       →  uri + cid
content (HTML)           →  text + facets (→ convert to HTML)
created_at               →  createdAt
visibility               →  (always public)
media_attachments        →  embed.images
card                     →  embed.external
reblog                   →  (via repost record)
quote                    →  embed.record
in_reply_to_id           →  reply.parent.uri
favourited               →  viewer.like (URI or undefined)
reblogged                →  viewer.repost (URI or undefined)
account.acct             →  author.handle + author.did
```

---

## Feature Compatibility Matrix

| Feature | Mastodon | Bluesky | Impact |
|---------|----------|---------|--------|
| Home timeline | Yes | Yes | Core feature |
| Local timeline | Yes | No | Mastodon-only tab |
| Federated timeline | Yes | No | Mastodon-only tab |
| Custom feeds | No | Yes | **Bluesky-only, major feature** |
| Notifications | Yes | Yes | Different types, same concept |
| Post/Reply | Yes | Yes | Different limits (500 vs 300) |
| Like | Yes | Yes | Same concept |
| Boost/Repost | Yes | Yes | Same concept |
| Quote posts | Yes (4.4+) | Yes | Both support |
| Bookmarks | Yes | No | Mastodon-only |
| Polls | Yes | No | Mastodon-only |
| Content warnings | Yes | No | Mastodon-only |
| Visibility settings | Yes (4 options) | No | Mastodon-only |
| Edit posts | Yes | No | Mastodon-only |
| Delete posts | Yes | Yes | Both support |
| Search | Yes | Yes | Different capabilities |
| Starter packs | No | Yes | Bluesky-only |
| Labels/moderation | Server-side | Client labels | Different systems |

**Feature divergence: ~40%** - Too high for comfortable abstraction.

---

## Reusability for Separate App

### Directly Reusable as Templates (~35%)

| Component | Reusability | Notes |
|-----------|-------------|-------|
| Silica UI framework | 100% | DockedPanel, ListView, themes |
| MediaBlock/MediaFullScreen | 90% | Just data binding changes |
| ProfileImage, ProfileHeader | 80% | Field name remapping |
| NavigationPanel | 95% | Minor label changes |
| EmojiSelect | 100% | Universal |
| MyList/SlideshowView | 70% | Core pattern reusable, pagination differs |
| Cover page | 95% | Minor branding |

### Must Be Rewritten (~65%)

| Component | Why |
|-----------|-----|
| Bluesky.js (new) | XRPC protocol, JWT auth, different endpoints |
| BlueskyWorker.js (new) | Completely different JSON, facets→HTML conversion |
| LoginPage.qml (new) | App passwords + handle login, not OAuth |
| VisualContainer.qml (fork) | All field names differ |
| MainPage.qml (fork) | Different timeline types |
| API.js (fork) | Different state management, no instance concept |

---

## MVP Plan: Separate Bluesky App

### MVP Scope

```
┌─────────────────────────────────────────────────────┐
│                    MVP Scope                         │
├─────────────────────────────────────────────────────┤
│ IN (v1.0)                  │ OUT (v2+)              │
├────────────────────────────┼────────────────────────┤
│ Home timeline              │ Custom feeds/algorithms│
│ Notifications              │ Discover/What's Hot    │
│ View threads               │ Search                 │
│ Post text                  │ Image/video upload     │
│ Like/Repost/Reply          │ Quote posts            │
│ View profiles              │ Follow/unfollow        │
│ View images (read-only)    │ Lists                  │
│ Single account             │ Multi-account          │
│ Pull-to-refresh            │ Streaming/live updates │
│ Basic settings             │ Mute/block             │
└────────────────────────────┴────────────────────────┘
```

### Core User Journeys (MVP)

| Journey | Description | Priority |
|---------|-------------|----------|
| **Authentication** | Login with handle + app password | P0 |
| **Home Timeline** | View "Following" feed | P0 |
| **View Post/Thread** | Tap post → see conversation | P0 |
| **Create Post** | Text post (300 chars) | P0 |
| **Interactions** | Like, repost, reply | P0 |
| **View Profile** | See user's posts, bio, follow counts | P0 |
| **Notifications** | Likes, reposts, follows, mentions | P0 |

### Technical Components

#### New Files Needed

| File | Purpose | Est. Lines | Effort |
|------|---------|------------|--------|
| `Bluesky.js` | XRPC client, JWT auth, token refresh | ~300 | 8h |
| `BlueskyWorker.js` | Parse posts, notifications, facets→HTML | ~400 | 12h |
| `BlueskyAPI.js` | State management, session storage | ~200 | 4h |
| `LoginPage.qml` | Bluesky login flow | ~150 | 4h |

#### Adapted from Tooter

| File | Changes Needed | Effort |
|------|----------------|--------|
| `VisualContainer.qml` | Rename fields, remove Mastodon-specific | 6h |
| `MainPage.qml` | Simplify to Home + Notifications | 3h |
| `ConversationPage.qml` | Adapt for Bluesky threads | 4h |
| `ProfilePage.qml` | Bluesky profile structure | 4h |
| `MyList.qml` | Cursor-based pagination | 3h |
| `MiniHeader.qml` | Minor field renames | 1h |
| `MediaBlock.qml` | Bluesky image embed format | 2h |
| Navigation, Cover, etc. | Minimal changes | 2h |

### Bluesky Data Model

```javascript
// Bluesky Post → App Model
{
    // Identity
    id: post.uri,                      // "at://did:plc:xxx/app.bsky.feed.post/yyy"
    cid: post.cid,                     // Content hash for mutations

    // Content
    content: post.record.text,         // Plain text
    contentHtml: renderFacets(post),   // Convert facets to HTML links/mentions
    created_at: post.record.createdAt,

    // Author
    account_did: post.author.did,
    account_handle: post.author.handle,
    account_display_name: post.author.displayName,
    account_avatar: post.author.avatar,

    // Engagement
    likes_count: post.likeCount,
    reposts_count: post.repostCount,
    replies_count: post.replyCount,
    is_liked: post.viewer?.like,       // URI of like record if liked
    is_reposted: post.viewer?.repost,  // URI of repost record if reposted

    // Media
    images: post.embed?.images || [],

    // Thread context
    reply_parent: post.record.reply?.parent.uri,
    reply_root: post.record.reply?.root.uri
}
```

### API Endpoints for MVP

| Feature | Endpoint | Method |
|---------|----------|--------|
| Login | `com.atproto.server.createSession` | POST |
| Refresh token | `com.atproto.server.refreshSession` | POST |
| Home timeline | `app.bsky.feed.getTimeline` | GET |
| Get post thread | `app.bsky.feed.getPostThread` | GET |
| Create post | `com.atproto.repo.createRecord` | POST |
| Like | `com.atproto.repo.createRecord` (type: like) | POST |
| Unlike | `com.atproto.repo.deleteRecord` | POST |
| Repost | `com.atproto.repo.createRecord` (type: repost) | POST |
| Unrepost | `com.atproto.repo.deleteRecord` | POST |
| Get profile | `app.bsky.actor.getProfile` | GET |
| Notifications | `app.bsky.notification.listNotifications` | GET |

### MVP Screens

```
┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│   Login     │───▶│  MainPage   │───▶│  Thread     │
│             │    │ ┌─────────┐ │    │  View       │
│ [handle]    │    │ │Home     │ │    │             │
│ [app pass]  │    │ │Timeline │ │    │ [Post]      │
│             │    │ └─────────┘ │    │   └─replies │
│ [Login]     │    │ ┌─────────┐ │    │             │
└─────────────┘    │ │Notifs   │ │    └─────────────┘
                   │ └─────────┘ │           │
                   └─────────────┘           ▼
                          │           ┌─────────────┐
                          ▼           │  Profile    │
                   ┌─────────────┐    │  Page       │
                   │  Compose    │    │             │
                   │             │    │ [avatar]    │
                   │ [textarea]  │    │ [bio]       │
                   │ 300 chars   │    │ [posts]     │
                   │ [Post]      │    └─────────────┘
                   └─────────────┘
```

### Effort Summary

| Phase | Tasks | Hours |
|-------|-------|-------|
| **Core Infrastructure** | Bluesky.js, auth, session, token refresh | 12h |
| **Data Layer** | BlueskyWorker.js, parsing, facets→HTML | 14h |
| **Timeline** | Home feed, pull-to-refresh, cursor pagination | 8h |
| **Posts** | View thread, create post, like/repost/reply | 10h |
| **Notifications** | List, tap to navigate | 6h |
| **Profile** | View profile page | 4h |
| **Polish** | Error handling, loading states, edge cases | 8h |
| **Testing** | Manual testing, bug fixes | 8h |
| **Total** | | **~70h** |

---

## Post-MVP Roadmap

| Version | Features |
|---------|----------|
| v1.1 | Image viewing improvements, follow/unfollow |
| v1.2 | Search (users, posts) |
| v1.3 | Image upload |
| v2.0 | Custom feeds, multi-account |
| v2.1 | Quote posts, mute/block |
| v3.0 | Video support, lists, starter packs |

---

## Conclusion

Building a **separate Bluesky app** is the recommended approach because:

1. **Lower initial effort** (70h vs 100-130h for dual-platform)
2. **Simpler architecture** - No abstraction layers, each app does one thing well
3. **Better UX** - Can optimize for each platform's unique features
4. **Easier maintenance** - Bugs are isolated, features don't conflict
5. **Flexibility** - Bluesky app can evolve with AT Protocol without affecting Mastodon app

The ~35% of reusable components (Silica UI patterns, media handling, navigation) serve as a solid template, but runtime code sharing between platforms adds more complexity than it saves.

**Next step:** Create new repository `harbour-skies` (or similar) and begin MVP implementation.

---

## MVP Implementation Status

### Completed Components

| Component | File | Status |
|-----------|------|--------|
| XRPC Client | `qml/lib/Bluesky.js` | Done |
| Session/State Management | `qml/lib/API.js` | Done |
| Data Parser (facets→HTML) | `qml/lib/Worker.js` | Done |
| Login Page | `qml/pages/LoginPage.qml` | Done |
| Main Page (Timeline tabs) | `qml/pages/MainPage.qml` | Done |
| Post Display | `qml/pages/components/VisualContainer.qml` | Done |
| Media Display | `qml/pages/components/MediaBlock.qml` | Done |
| Full-screen Media | `qml/pages/components/MediaFullScreen.qml` | Done |
| Thread View | `qml/pages/ConversationPage.qml` | Done |
| Profile Page | `qml/pages/ProfilePage.qml` | Done |
| Post Composer | `qml/pages/ComposePage.qml` | Done |
| Navigation Panel | `qml/pages/components/NavigationPanel.qml` | Done |
| Timeline List | `qml/pages/components/MyList.qml` | Done |
| Settings Page | `qml/pages/SettingsPage.qml` | Done |
| App Entry Point | `qml/harbour-skeeter.qml` | Done |
| Cover Page | `qml/cover/CoverPage.qml` | Done |

### Implemented Features

- [x] Login with handle + app password
- [x] JWT token management with auto-refresh
- [x] Home timeline with cursor-based pagination
- [x] Notifications list
- [x] View post threads
- [x] Create text posts (300 char limit)
- [x] Like posts
- [x] Repost posts
- [x] Reply to posts
- [x] View user profiles
- [x] View images (read-only)
- [x] Pull-to-refresh
- [x] Auto-load more on scroll
- [x] Link preview cards
- [x] Quote post display
- [x] Rich text rendering (mentions, links, tags via facets)

### Remaining for MVP Polish

- [ ] Error handling improvements
- [ ] Loading state refinements
- [ ] Edge case handling
- [ ] Manual testing on device
- [ ] Bug fixes
