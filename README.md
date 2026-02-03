# novel-translation

Novel Translation — ứng dụng dịch truyện (MVP)

Mục tiêu: scaffold một **Next.js + TypeScript** app với **Tailwind CSS** và **Supabase** (Auth + Postgres + Storage). Bao gồm các trang: Landing, Auth, Workspace, Project Dashboard (sơ bộ).

## Cấu trúc & setup nhanh

1. Sao chép repository và cài deps:

```bash
pnpm install
# hoặc
npm install
```

2. Thiết lập environment variables (xem `.env.example`):
- NEXT_PUBLIC_SUPABASE_URL
- NEXT_PUBLIC_SUPABASE_PUBLISHABLE_DEFAULT_KEY (publishable/anon key cho client dev)

  Ví dụ (giá trị dev mặc định được cung cấp cho repo này):

  ```bash
  NEXT_PUBLIC_SUPABASE_URL=https://pmyujaxgsrvebjjbmbab.supabase.co
  NEXT_PUBLIC_SUPABASE_PUBLISHABLE_DEFAULT_KEY=sb_publishable_mwimADP0EJQfXxT_r0NHHQ_WR0XNetQ
  ```

  > Lưu ý: giá trị ở trên là publishable/anon key dùng cho client dev. **Không** commit bất kỳ `SERVICE_ROLE` hoặc secret key nào vào repo.

- SUPABASE_SERVICE_ROLE_KEY (chỉ dùng trên server)
- GEMINI_API_KEY (tùy chọn) — đặt trong `.env.local` nếu muốn thử Gemini TTS/Translate; nếu thiếu hoặc trả 403, ứng dụng sẽ fallback về giải pháp text-only / Web Speech API.

> Mẹo: dùng bí mật của hosting (Vercel/Netlify/Render) để lưu `GEMINI_API_KEY` khi deploy.

3. Chạy dev server:

```bash
pnpm dev
```

## Ghi chú
- Thư mục `app/` chứa pages (Next.js App Router).
- `lib/supabaseClient.ts` tạo client Supabase cho frontend.
- `db/schema.sql` chứa schema cơ bản để import vào Supabase.

---

## Database migrations & seed ✅

Có hai cách để áp dụng schema và seed data:

1) Supabase Dashboard (nhanh):
   - Vào project Supabase của bạn -> SQL Editor.
   - Chạy nội dung `db/migrations/001_initial.sql` để tạo bảng.
   - Chạy `db/migrations/002_seed.sql` để chèn dữ liệu demo.

2) Supabase CLI (tự động hóa):
   - Cài đặt Supabase CLI: `npm install -g supabase`.
   - Tạo folder migrations trong dự án (đã có `db/migrations/`).
   - Nếu bạn muốn push trực tiếp: `supabase db push --db-url "postgresql://<user>:<pass>@<host>:<port>/<db>"` (tham khảo docs Supabase cho quyền và cách cấu hình chi tiết).

Gợi ý: nếu bạn chưa có Supabase project, tạo 1 project miễn phí, lấy `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`, và `SUPABASE_SERVICE_ROLE_KEY` để thêm vào `.env.local`.

## API dịch mẫu

- Endpoint: `POST /api/translate`
- Body (JSON): `{ "chapterId"?: string, "text"?: string, "styleId"?: string }`
- Hành vi: nếu `chapterId` được truyền, API sẽ lấy `content_source` từ bảng `chapters`, áp dụng style & glossary, gọi model (OpenAI) và lưu `content_translation` + ghi `translation_jobs`.

Yêu cầu biến môi trường thêm:
- `OPENAI_API_KEY` - API key để gọi OpenAI (hoặc thay bằng endpoint model của bạn)
- `DEFAULT_AI_MODEL` - (tuỳ chọn) ví dụ `gpt-3.5-turbo`.

Ví dụ (curl):

```bash
curl -X POST "http://localhost:3000/api/translate" \
  -H "Content-Type: application/json" \
  -d '{ "chapterId": "33333333-3333-3333-3333-333333333333", "styleId": "55555555-5555-5555-5555-555555555555" }'
```

---

Nếu bạn muốn, tôi có thể tiếp tục: tạo UI nút "Translate" trong Chapter Editor hoặc thêm queue/worker để xử lý nhiều job cùng lúc.

---

## New features added

- **Review UI**: sentence-level review (Accept / Reject per sentence) in the Chapter Editor. Use the "Review" tab in a chapter to accept/reject sentences. ✅
- **Queue + Worker**: translate API can now enqueue jobs (default) and a lightweight worker (`workers/translateWorker.ts`) processes pending jobs. Run with `pnpm worker` or `npm run worker`. ✅
- **Job status**: check job status at `GET /api/translate/status/:jobId`. ✅
- **Workspace members**: migration `db/migrations/003_workspace_members.sql` added for storing member roles. ✅
- **UI polish**: header now shows signed-in user and sign-out; added toast messages for user feedback. ✅

---

Worker usage (local):
1. Ensure `.env.local` has `SUPABASE_SERVICE_ROLE_KEY`, `OPENAI_API_KEY`, and optionally `DEFAULT_AI_MODEL` set.
2. Apply migrations (run `db/migrations/*` in Supabase SQL Editor or use Supabase CLI).
3. Run the worker:

```bash
pnpm worker
# or
npm run worker
```

Notes on the worker:
- The worker atomically claims jobs by updating `status` to `processing`, increments `attempts`, and sets `started_at`.
- It updates `progress` (0-100) during the pipeline and sets `completed_at` on success.
- Failed jobs are requeued with exponential backoff (configurable via `WORKER_MAX_ATTEMPTS`) and `next_run_at`.
- Permanent failures (exceeded attempts) are marked `failed` and recorded in `last_error`.
- The worker handles SIGINT/SIGTERM and will shutdown gracefully between job runs.
- API endpoints available:
  - `POST /api/translate` (body: `{ chapterId?, text?, styleId?, enqueue? }`) — requires Authorization header for chapter operations.
  - `GET /api/translate/status/:jobId` — get job status (requires Authorization header).
  - `GET /api/translate/jobs?chapterId=...` — list jobs for a chapter (requires Authorization header).
  - `POST /api/translate/cancel/:jobId` — cancel a pending/processing job (requires Authorization header).

Client updates & realtime:
- When enqueuing a job (default behavior), the Chapter Editor now subscribes to Supabase Realtime events for that job and receives live updates (status/progress/result).
- The Chapter Editor also joins a Realtime presence channel for the chapter so collaborators can see who is currently editing/viewing the chapter.
- Presence requires users to be signed in; the client will show "Sign in to collaborate" if unauthenticated.
- API endpoints that operate on chapter data or jobs require the user's access token in the `Authorization: Bearer <access_token>` header (the frontend automatically includes it when the user is signed in).
- If Realtime is unavailable, the client will fallback to polling via `GET /api/translate/status/:jobId` (polling previously in place).
- When job completes, the translation text is auto-loaded into the editor and you can Save to persist it to the `chapters` table.

Realtime & Presence setup notes:
- Ensure Realtime is enabled for your Supabase project (check the project settings -> Realtime).
- The Supabase client uses the signed-in user's session to authenticate realtime connections; ensure your frontend has the Supabase client configured and users sign in.
- Presence channels use `channel.track()` and `channel.untrack()`; this implementation tracks `{ user: { id, email, name }, cursor? }` for display and cursor sync.
- Cursor & selection sync: the Chapter Editor broadcasts cursor ranges using the presence entry (via `channel.track({ user, cursor })`) so other collaborators see remote cursors. This is a lightweight approach (no CRDT) and suitable for presence/cursor awareness — for live collaborative editing you'd want Tiptap + awareness + CRDT (e.g., Yjs) in a follow-up.
- Sentry: set `SENTRY_DSN` env var to capture worker exceptions in Sentry (optional).
- Prometheus metrics: the app exposes metrics at `GET /api/metrics` (optionally protect with `METRICS_AUTH_TOKEN` header `x-metrics-auth`).

---

## Supabase schema & Storage bucket 🔧

- Có file `supabase_schema.sql` ở root của repo — chạy file này trong **Supabase SQL Editor** hoặc dùng **Supabase CLI** (`supabase db push` / `supabase db seed`) để tạo các bảng `projects`, `chapters`, `glossary_terms`, `translation_jobs`, `workspace_members` và 1 số hàm/trigger hỗ trợ.
- Tạo một Storage bucket tên **covers** (public) để lưu ảnh bìa. Nếu upload thất bại, UI sẽ hiển thị cảnh báo kèm hướng dẫn tạo bucket và kiểm tra quyền truy cập.

## Acceptance criteria (MVP) ✅

Ứng dụng phải đáp ứng các mục sau để gọi là hoàn thành MVP (kiểm thử local):

1. `pnpm install` && `pnpm dev` chạy và hiển thị Landing page.
2. Đăng nhập/đăng ký hoạt động (sử dụng publishable key + Supabase project đã áp dụng schema).
3. Tạo project local (lưu `localStorage`), mở Dashboard, upload cover (local flow).
4. Push (local -> cloud) và Pull (cloud -> local) hoạt động khi Supabase có schema.
5. Glossary CRUD hoạt động (local & cloud).
6. ChapterEditor: rule-based translate chạy; AI-translate hoạt động khi `GEMINI_API_KEY` hợp lệ; nếu không có key thì app không crash và đề xuất fallback (text-only hoặc Web Speech API cho TTS).
7. Reader: public chapters hiển thị; TTS fallback to Web Speech API nếu Gemini inaccessible; modal hướng dẫn khi cần API key có billing.
8. Unit tests: cover `ruleBasedTokenize/translate` và `map` functions (sử dụng `pnpm test`).

## Quick start & test 🧪

1. Tạo file `.env.local` với ít nhất các biến sau (dev):

```bash
NEXT_PUBLIC_SUPABASE_URL=https://pmyujaxgsrvebjjbmbab.supabase.co
NEXT_PUBLIC_SUPABASE_PUBLISHABLE_DEFAULT_KEY=sb_publishable_mwimADP0EJQfXxT_r0NHHQ_WR0XNetQ
# Nếu muốn thử Gemini (tuỳ chọn):
# GEMINI_API_KEY=your_gemini_api_key_here
```

2. Áp dụng schema (Supabase SQL Editor hoặc CLI):

- Vào SQL Editor của project Supabase và dán nội dung `supabase_schema.sql`, hoặc
- Dùng Supabase CLI: `supabase db push --file supabase_schema.sql` (tham khảo docs Supabase về cách dùng).

3. Chạy app & tests:

```bash
pnpm install
pnpm dev
pnpm test
```

---

## Những thay đổi trong repo

- Thêm `supabase_schema.sql` (schema + seed demo).
- Cập nhật `README.md` với hướng dẫn Supabase (giá trị publishable key demo), GEMINI_API_KEY, checklist acceptance và hướng dẫn tạo bucket `covers`.

If you want, I can now:
- Create a branch `feature/supabase-schema-and-readme`, commit these files, and open a PR with the checklist.
- Or continue implementing other priority items from the prompt (dataService hardening, geminiService fallback, tests, accessibility fixes).

Chọn 1 hành động: tạo branch + PR (tôi sẽ thao tác git & mở PR), hoặc tiếp tục với task cụ thể nào khác (VD: tests cho `ruleBasedService`).



