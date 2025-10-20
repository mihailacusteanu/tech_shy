## 🧠 Goal
Cache images **locally in the browser** so they don’t need to be re-downloaded repeatedly in a Phoenix LiveView chat app.

---

## 🧰 Client-Side Caching Strategy

### ✅ Recommended: **Cache API + LiveView Hook**
- Browser Cache API allows storing fetched files persistently.
- Ideal for image URLs.
- Survives page reloads.

#### Example LiveView Template:
```elixir
<img phx-hook="CacheImageHook" data-url={@image_url} />
```

#### Example JavaScript Hook:
```javascript
let CacheImageHook = {
  mounted() {
    const imageUrl = this.el.dataset.url;
    const img = this.el;

    caches.open('chat-images-v1').then(cache => {
      cache.match(imageUrl).then(response => {
        if (response) {
          // ✅ Found in cache
          response.blob().then(blob => {
            img.src = URL.createObjectURL(blob);
          });
        } else {
          // ⬇️ Fetch and store
          fetch(imageUrl).then(res => {
            cache.put(imageUrl, res.clone());
            res.blob().then(blob => {
              img.src = URL.createObjectURL(blob);
            });
          });
        }
      });
    });
  }
}
```

✅ **Benefits:**
- Download happens once.
- Works offline.
- No repeated network cost.
- Instant loading after caching.

---

## 🧽 Cache Invalidation
- Use versioning in URL, e.g. `image.jpg?v=123`.
- Clear cache periodically with `cache.keys()`.
- Or set up simple rules in JS for pruning.

---

## 🧰 Alternative: Service Worker (Advanced)
- Intercept image fetches globally.
- Respond from cache or fetch and store.
- Ideal for PWAs or large-scale chat apps.

---

## 🧰 IndexedDB (Optional)
- For more control and metadata.
- Useful if tagging images or setting expiration.
- More complex to implement.

---

## 🧭 Comparison
| Technique              | Complexity | Performance | Offline | Ideal Use Case                      |
|-------------------------|------------|-------------|---------|---------------------------------------|
| Cache API (Hook)         | ⭐ Simple   | ⚡ Fast      | ✅ Yes | Most chat apps                        |
| Service Worker Cache     | 🧠 Medium  | ⚡⚡ Faster   | ✅ Yes | PWAs, big chat histories              |
| IndexedDB Manual Storage | 🧰 Complex | ⚡ Medium    | ✅ Yes | Advanced metadata control            |

---

## 🏁 Recommendation
- Use **Cache API with a LiveView hook** for most projects.
- Use versioning to handle cache invalidation.
- Consider Service Worker only if you need global interception or full offline mode.

✅ This pattern gives **zero repeat network requests** and **instant loading** for cached images.