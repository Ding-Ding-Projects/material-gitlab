// Material GitLab Host window. Plain DOM, no framework, no network except the dim sum photo
// from the public catalog (with a labelled placeholder when it cannot load).

type ProblemState = { enabled: boolean; repo: null | { owner: string; name: string; login: string }; count: number; preview: null | { id: string; entries: Array<{ category: string; code: string; count: number; versions: string[] }> }; next: number; lastSentAt: number; lastError: string; ghReady: boolean };
type ApiKV = { key: string; value: string; enabled?: boolean };
type ApiReq = { id: string; name: string; method: string; url: string; headers: ApiKV[]; query: ApiKV[]; auth: { type: 'none' } | { type: 'bearer'; token: string } | { type: 'basic'; username: string; password: string } | { type: 'apikey'; key: string; value: string; in: 'header' | 'query' }; body: { mode: 'none' } | { mode: 'raw'; raw: string; language: 'json' | 'text' | 'xml' } | { mode: 'urlencoded'; urlencoded: ApiKV[] } };
type ApiResult = { ok: true; status: number; statusText: string; ms: number; size: number; truncated: boolean; headers: Array<[string, string]>; body: string; url: string; missing: string[] } | { ok: false; error: string; missing: string[] };
type ResetKind = 'reset' | 'banked' | 'boost' | 'unlock' | 'credits' | 'note';
type ResetEvent = { id: string; at: number; kind: ResetKind; state: string; summary: string; url: string | null };
type ResetState = { enabled: boolean; forecast: null | { chance24: number | null; chance48: number | null; confidence: string | null; lastResetAt: number | null; updatedAt: number | null }; events: ResetEvent[]; readAt: number | null; error: string; nextAt: number; source: string };
interface HostApi {
  info(): Promise<AppInfo>;
  run(action: Action, consent: boolean): Promise<RunResult>;
  cancel(): Promise<boolean>;
  readSettings(): Promise<{ exists: boolean; value?: HostSettings }>;
  writeSettings(value: HostSettings): Promise<{ ok: boolean; errors?: string[] }>;
  openExternal(url: string): Promise<boolean>;
  openWorkDir(): Promise<string>;
  folderInfo(): Promise<{ current: string; default: string; profile: string }>;
  pickFolder(): Promise<string | null>;
  moveFolder(target: string | null, mode: 'move' | 'fresh'): Promise<{ ok: boolean; error?: string; folder?: string; old?: string }>;
  onFolderProgress(cb: (p: unknown) => void): () => void;
  exportLog(text: string): Promise<boolean>;
  checkUpdate(): Promise<UpdateState>;
  building(): Promise<Building>;
  readVocabulary(): Promise<VocabResult | null>;
  applyVocabulary(text: string): Promise<VocabResult>;
  clearVocabulary(): Promise<boolean>;
  restartToUpdate(): Promise<boolean>;
  resetState(): Promise<ResetState>;
  resetWant(on: boolean): Promise<ResetState>;
  resetEnabled(on: boolean): Promise<ResetState>;
  resetRefresh(): Promise<ResetState>;
  onResetUpdate(cb: (s: unknown) => void): () => void;
  apiSend(req: ApiReq, scopes: { local?: ApiKV[]; environment?: ApiKV[]; collection?: ApiKV[]; global?: ApiKV[] }): Promise<ApiResult>;
  problems(): Promise<ProblemState>;
  setProblems(v: { enabled?: boolean; owner?: string; name?: string }): Promise<{ ok: boolean; error?: string; state?: ProblemState }>;
  problemsSignIn(): Promise<boolean>;
  sendProblems(): Promise<{ ok: boolean; error?: string; state: ProblemState }>;
  clearProblems(): Promise<ProblemState>;
  windowControl(what: 'minimize' | 'maximize' | 'close'): void;
  onOutput(cb: (p: unknown) => void): () => void;
  onDone(cb: (p: unknown) => void): () => void;
  onUpdate(cb: (p: unknown) => void): () => void;
  onMaximized(cb: (p: unknown) => void): () => void;
}
type Action = 'start' | 'stop' | 'health' | 'status' | 'logs';
type HostSettings = { hostname: string; httpPort: number; sshPort: number; memoryGb: number; cpus: number };
type VocabResult = { ok: true; vocabulary: { schemaVersion: 1; entries: Record<string, string> }; headline: string } | { ok: false; error: string };
type StepState = 'waiting' | 'running' | 'done' | 'failed' | 'skipped';
type BuildJob = { name: string; state: StepState; url: string; steps: Array<{ name: string; state: StepState; url: string }>; done: number; total: number };
type Building = { state: 'none' } | { state: 'unknown'; reason: string } | { state: 'disabled'; scope: string; account: string; message: string; doing: string; settingsUrl: string } | { state: 'building'; run: number; sha: string; title: string; startedAt: string; url: string; estimateMinutes: number | null; jobs: BuildJob[]; done: number; total: number; failedAt: string | null };
type UpdateState = { state: 'idle' | 'checking' | 'current' | 'unavailable' | 'ready'; version?: string; detail?: string };
type AppInfo = { version: string; platform: string; workDir: string; hasEnv: boolean; running: Action | null; update: UpdateState };
type Health = { docker: string; container: string; address: string | null };
type RunResult = { ok: boolean; code?: number; error?: string; health?: Health };

// The preload exposes this as a read-only global named host. A top-level const of the same name
// is a SyntaxError in a classic script and left the whole window blank, so only declare its type.
declare const host: HostApi;

// ---- Storage -------------------------------------------------------------------------------
const STORE = 'material-gitlab-host.v1';
type Prefs = {
  lang: 'en' | 'yue' | 'both';
  funnyEn: number;
  funnyYue: number;
  theme: 'system' | 'light' | 'dark';
  density: 'comfortable' | 'compact';
  seed: string;
  classic: boolean;
  fontScale: number;
  displayName: string;
  adhd: { focus: boolean; lowStim: boolean; timer: boolean; next: boolean };
  a11y: { contrast: boolean; largeTargets: boolean; reduceMotion: boolean; focusRing: boolean };
  setup: { done: boolean; step: number; installDocker: boolean; firewall: boolean; target: 'docker' | 'appliance' };
  tabs: { order: string[]; closed: string[]; seen: string[]; pinned: string[]; active: string };
  logRegex: boolean;
  bannerDismissed: string;
  mess: { on: boolean; lastAt: number; quietFrom: number; quietTo: number };
  sound: { on: boolean; volume: number };
};
const DEFAULTS: Prefs = {
  lang: 'en',
  funnyEn: 5,
  funnyYue: 5,
  theme: 'system',
  density: 'comfortable',
  seed: '#ff7a59',
  classic: false,
  fontScale: 100,
  displayName: '',
  adhd: { focus: false, lowStim: false, timer: false, next: false },
  a11y: { contrast: false, largeTargets: false, reduceMotion: false, focusRing: false },
  setup: { done: false, step: 0, installDocker: true, firewall: true, target: 'docker' },
  tabs: { order: [], closed: [], seen: [], pinned: [], active: 'overview' },
  logRegex: false,
  bannerDismissed: '',
  mess: { on: true, lastAt: 0, quietFrom: 22, quietTo: 8 },
  sound: { on: true, volume: 50 },
};
function loadPrefs(): Prefs {
  try {
    const raw = JSON.parse(localStorage.getItem(STORE) || '{}');
    return {
      ...DEFAULTS,
      ...raw,
      adhd: { ...DEFAULTS.adhd, ...(raw.adhd || {}) },
      a11y: { ...DEFAULTS.a11y, ...(raw.a11y || {}) },
      setup: { ...DEFAULTS.setup, ...(raw.setup || {}) },
      tabs: { ...DEFAULTS.tabs, ...(raw.tabs || {}) },
      mess: { ...DEFAULTS.mess, ...(raw.mess || {}) },
      sound: { ...DEFAULTS.sound, ...(raw.sound || {}) },
    };
  } catch {
    return structuredClone(DEFAULTS);
  }
}
const prefs = loadPrefs();
const userSet = new Set<string>(JSON.parse(localStorage.getItem(`${STORE}.set`) || '[]'));
function save(key?: string): void {
  if (key) userSet.add(key);
  try {
    localStorage.setItem(STORE, JSON.stringify(prefs));
    localStorage.setItem(`${STORE}.set`, JSON.stringify([...userSet]));
  } catch {
    /* Storage can be full or blocked; the window keeps working with in-memory values. */
  }
}

// ---- Language and funny levels -------------------------------------------------------------
// Each entry is [English serious, English playful, Cantonese serious, Cantonese playful]. The
// playful wording is used from funny level 3 upward. Facts never change between the two.
type Entry = [string, string, string, string];
const S: Record<string, Entry> = {
  'palette.open': ['Search everything', 'Find anything', '搜尋全部', '乜都搵得到'],
  'window.minimize': ['Minimize', 'Minimize', '縮細', '縮細'],
  'window.maximize': ['Maximize', 'Maximize', '放大', '放大'],
  'window.close': ['Close', 'Close', '關閉', '關閉'],
  'tab.overview': ['Overview', 'Overview', '總覽', '總覽'],
  'tab.setup': ['Setup', 'Setup', '設定精靈', '設定精靈'],
  'tab.logs': ['Logs', 'Logs', '記錄', '記錄'],
  'tab.settings': ['Settings', 'Settings', '設定', '設定'],
  'ap.classic': ['Classic look', 'Classic look', '經典外觀', '老派外觀'],
  'ap.classic.info': ['Swaps every Material style for plain system controls, with no animation, so the window uses less memory. Every feature stays.', 'Plain system controls, zero animation, less memory. Nothing goes missing.', '將所有 Material 樣式換成普通系統控制項，冇動畫，用少啲記憶體。所有功能照用。', '普通系統款，冇動畫，慳記憶體，功能一樣齊。'],
  'tab.confusion': ['🐤', '🐤', '🐤', '🐤'],
  'set.groups': ['Settings groups', 'Settings groups', '設定分類', '設定分類'],
  'cf.title': ['What is happening right now', 'What is going on right now', '而家發生緊乜嘢', '而家搞緊乜'],
  'cf.label': ['Running jobs, queue and problems', 'Jobs, queue and problems', '執行中、排隊同問題', '做緊、排緊同出事'],
  'cf.running': ['Running now', 'Running now', '執行緊', '做緊'],
  'cf.idle': ['Nothing is running.', 'All quiet. Nothing running.', '冇嘢執行緊。', '靜晒，冇嘢做緊。'],
  'cf.queue': ['Queue', 'Queue', '排隊', '排隊'],
  'cf.queueEmpty': ['Nothing is waiting.', 'Nobody in the queue.', '冇嘢排緊隊。', '冇人排隊。'],
  'cf.after': ['Runs after {after}', 'Up after {after}', '{after} 之後做', '等 {after} 完先做'],
  'cf.remove': ['Remove', 'Remove', '移除', '拎走'],
  'cf.problems': ['Problems', 'Problems', '問題', '出事'],
  'cf.noProblems': ['No problems since this window opened.', 'Clean sheet since this window opened.', '開咗呢個視窗之後冇問題。', '開窗至今冇出事。'],
  'cf.failed': ['{action} failed at {time} (exit {code})', '{action} tripped at {time} (exit {code})', '{action} 喺 {time} 失敗（退出碼 {code}）', '{action} {time} 撞板（退出碼 {code}）'],
  'cf.retry': ['Try again', 'Try again', '再試', '再嚟'],
  'cf.logs': ['Open logs', 'Open logs', '開記錄', '睇記錄'],
  'cf.clear': ['Clear problems', 'Clear problems', '清除問題', '清走問題'],
  'run.queued': ['{action} is queued and runs after {after}.', '{action} is in line, right after {after}.', '{action} 已排隊，{after} 之後做。', '{action} 排咗隊，等 {after} 完先做。'],
  'tab.preferences': ['Preferences', 'Preferences', '偏好', '偏好'],
  'tab.appearance': ['Appearance', 'Appearance', '外觀', '外觀'],
  'mess.ask': ['Did you clean the mess yet?', 'Did you clean the mess yet?', '你執咗啲垃圾未呀？', '執咗啲垃圾未呀？'],
  'mess.atom': ["Your brother's expectations are sky high. Even an atom growing wrong will start a war!", "Your brother's expectations are sky high. Even an atom growing wrong will start a war!", '你阿哥嘅期望高到上天。就算一粒原子長錯咗都會開戰！', '你阿哥期望高到上天，一粒原子長錯都會開戰！'],
  'mess.done': ['Done', 'Done', '執咗', '執咗'],
  'mess.later': ['In an hour', 'Later', '一個鐘後', '遲啲'],
  'mess.off': ['Turn off', 'Turn off', '關閉', '閂咗佢'],
  'pref.mess': ['Clean-up reminder every 3 hours', 'Clean-up nudge every 3h', '每 3 小時提你執嘢', '每 3 個鐘提你執嘢'],
  'pref.mess.quiet': ['Quiet hours (no reminder)', 'Quiet hours', '安靜時段（唔提）', '安靜時段'],
  'soon.title': ['Update coming soon', 'Update coming soon', '更新就快嚟', '更新就嚟'],
  'soon.lead': ['Build {run} is being made. It is offered here once it is published; nothing installs by itself.', 'Build {run} is cooking. You get the offer once it ships; nothing installs on its own.', '第 {run} 版建置緊。發佈之後先會喺度提你，唔會自己安裝。', '第 {run} 版整緊，出咗先提你，唔會自己裝。'],
  'soon.started': ['Started {time} · {elapsed} min so far', 'Started {time} · {elapsed} min in', '{time} 開始 · 已經 {elapsed} 分鐘', '{time} 開始 · {elapsed} 分鐘'],
  'soon.estimate': ['Estimate: about {min} min in total, from recent builds', 'Usually about {min} min', '估計：根據最近幾次，大約 {min} 分鐘', '通常大約 {min} 分鐘'],
  'soon.noEstimate': ['No estimate yet: no recent finished build to go on', 'No estimate yet', '未有估計：最近冇完成嘅建置', '未有估計'],
  'soon.contains': ['Contains: {title}', 'Contains: {title}', '包括：{title}', '包括：{title}'],
  'soon.failed': ['This build failed at {step}. Open the log to see the line.', 'Failed at {step}. Open the log.', '呢次建置喺 {step} 失敗。打開紀錄睇吓。', '喺 {step} 爆咗，睇吓紀錄。'],
  'soon.open': ['Open the build log', 'Open the build log', '打開建置紀錄', '睇建置紀錄'],
  'soon.step.waiting': ['Waiting', 'Waiting', '等緊', '等緊'],
  'soon.step.running': ['Running', 'Running', '進行中', '做緊'],
  'soon.step.done': ['Done', 'Done', '完成', '搞掂'],
  'soon.step.failed': ['Failed', 'Failed', '失敗', '爆咗'],
  'soon.step.skipped': ['Skipped', 'Skipped', '略過', '跳過'],
  'menu.open': ['Open', 'Open', '打開', '打開'],
  'menu.up': ['Move up', 'Move up', '向上移', '移上'],
  'menu.down': ['Move down', 'Move down', '向下移', '移落'],
  'plog.title': ['Private problem log', 'Problem log', '私人問題記錄', '問題簿'],
  'plog.info': ['Groups this app\'s own failures into short, redacted batches (no paths, names or text) and, only when you turn it on, pushes them at most once an hour to a private GitHub repository you own, through the GitHub CLI.', 'Redacted failures, sent hourly to your private repo only when on.', '將呢個程式自己嘅失敗整理成簡短、已遮蔽嘅批次（冇路徑、名同文字），只有你開咗先會經 GitHub CLI 每個鐘最多一次推去你自己嘅私人倉庫。', '遮咗嘅錯誤，開咗先每個鐘推去你私人倉。'],
  'plog.count': ['{n} problems waiting', '{n} waiting', '{n} 個問題等緊', '{n} 個等緊'],
  'plog.signin': ['Sign in to the GitHub CLI', 'Sign in to gh', '登入 GitHub CLI', '登入 gh'],
  'plog.ready': ['GitHub CLI signed in', 'gh ready', 'GitHub CLI 已登入', 'gh 得咗'],
  'plog.owner': ['Repository owner', 'Owner', '倉庫擁有者', '主人'],
  'plog.repo': ['Private repository name', 'Repo', '私人倉庫名', '倉名'],
  'plog.check': ['Check and save', 'Check', '檢查並儲存', '檢查'],
  'plog.auto': ['Send automatically, at most once an hour', 'Auto send hourly', '自動傳送，每個鐘最多一次', '每個鐘自動送'],
  'plog.send': ['Send now', 'Send', '而家傳送', '送'],
  'plog.clear': ['Clear waiting problems', 'Clear', '清除等緊嘅問題', '清'],
  'plog.sent': ['Last sent {when}', 'Sent {when}', '上次傳送：{when}', '{when} 送咗'],
  'plog.err': ['Paused: {why}', 'Paused: {why}', '暫停：{why}', '停咗：{why}'],
  'plog.preview': ['What would be sent', 'Preview', '會傳送嘅內容', '睇下'],
  'vocab.title': ['Personal vocabulary', 'Your own words', '個人詞彙', '自己啲字'],
  'vocab.info': ['A local JSON file that swaps this window\'s wording for your own words. You can also drop the file anywhere on the window. It never leaves this computer.', 'Drop or pick a JSON file to swap the wording. Stays on this PC.', '一個本機 JSON 檔，將呢個視窗嘅用字換成你自己嘅字。都可以將個檔拖到視窗任何位置。唔會離開呢部電腦。', '拖或者揀個 JSON 檔換字，淨係留喺本機。'],
  'vocab.none': ['No file loaded. Original wording is shown.', 'No file yet.', '未載入檔案，顯示原本用字。', '未有檔案。'],
  'vocab.loaded': ['Loaded: {n} words replaced.', '{n} words swapped.', '已載入：換咗 {n} 個字。', '換咗 {n} 個字。'],
  'vocab.pick': ['Choose a JSON file', 'Pick a file', '揀 JSON 檔', '揀檔'],
  'vocab.clear': ['Clear and use original wording', 'Clear', '清除，用返原本用字', '清除'],
  'vocab.bad': ['That file was not applied: {why} Nothing changed.', 'Not applied: {why} Nothing changed.', '冇套用：{why} 乜都冇變。', '冇用到：{why} 冇變。'],
  'pref.sound': ['Action sounds', 'Sounds', '動作聲效', '聲效'],
  'pref.sound.info': ['Short sounds when a start, stop or file finishes or fails. They stay quiet during quiet hours; every message still shows on screen.', 'Little sounds for wins and fails. Quiet during quiet hours.', '開始、停止或者檔案完成或失敗時有短聲效。安靜時段唔會響；所有訊息照樣顯示。', '成功失敗都有聲，安靜時段唔響。'],
  'pref.sound.volume': ['Volume: {v}%', 'Volume {v}%', '音量：{v}%', '音量 {v}%'],
  'quick.address': ['GitLab has no address yet. Type the name or IP other devices will use, and save it here; it is the same value as Hostname in Settings.', 'No address yet. Set it right here, same as in Settings.', 'GitLab 未有地址。喺度輸入其他裝置用嘅名或者 IP 就儲存到，同設定入面嘅主機名係同一個值。', '未有地址，喺度填就得，同設定一樣。'],
  'tab.docs': ['Docs', 'Docs', '說明文件', '說明'],
  'docs.title': ['Documentation', 'Docs', '說明文件', '說明'],
  'docs.lead': ['Every feature article, bundled into this app. Works with no internet.', 'All the articles, offline.', '所有功能文章都包咗喺呢個 app，冇網都睇得。', '全部文章，離線都得。'],
  'docs.search': ['Search articles (pattern)', 'Search (pattern)', '搜尋文章（樣式）', '搵文章'],
  'docs.bad': ['That pattern is not valid; showing every article.', 'Bad pattern; showing all.', '樣式唔啱，顯示全部文章。', '樣式唔啱。'],
  'docs.none': ['No article matches.', 'Nothing matches.', '冇文章符合。', '冇嘢啱。'],
  'docs.count': ['{n} of {total} articles', '{n}/{total}', '{total} 篇入面 {n} 篇', '{n}/{total}'],
  'api.title': ['API runner', 'API', 'API 測試台', 'API'],
  'api.lead': ['Send HTTP requests with every common method, headers, query, body and auth. Use double-brace variables from an environment, the collection or globals, and import or export Postman collections. Requests are sent by this app, and nothing is shared.', 'Send requests, use double-brace variables, import and export Postman collections.', '用常見方法、標頭、查詢、內容同驗證發送 HTTP 請求。可以用環境、集合或者全域嘅雙括號變數，亦可以匯入匯出 Postman 集合。請求由呢個程式發出，唔會分享任何嘢。', '發請求、用雙括號變數、匯入匯出 Postman。'],
  'api.send': ['Send', 'Send', '發送', '射'],
  'api.new': ['New request', 'New', '新請求', '新'],
  'api.import': ['Import Postman collection', 'Import', '匯入 Postman 集合', '匯入'],
  'api.export': ['Export Postman collection', 'Export', '匯出 Postman 集合', '匯出'],
  'api.env': ['Environment', 'Env', '環境', '環境'],
  'api.vars': ['Variables (key=value, one per line)', 'Vars', '變數（key=value，每行一個）', '變數'],
  'api.headers': ['Headers (Name: value, one per line)', 'Headers', '標頭（Name: value，每行一個）', '標頭'],
  'api.query': ['Query (key=value, one per line)', 'Query', '查詢（key=value，每行一個）', '查詢'],
  'api.body': ['Body', 'Body', '內容', '內容'],
  'api.auth': ['Auth', 'Auth', '驗證', '驗證'],
  'api.missing': ['Not set: {names}', 'Missing: {names}', '未設定：{names}', '冇設：{names}'],
  'api.response': ['Response', 'Response', '回應', '回應'],
  'api.bad': ['Could not send: {why}', 'Failed: {why}', '發送唔到：{why}', '射唔到：{why}'],
  'draw.title': ['Drawing board', 'Draw', '畫板', '畫畫'],
  'draw.lead': ['Draw or annotate with seven pens. Keys 1 to 7 pick a pen, E the eraser, Shift keeps a line straight. Strokes stay on this computer.', 'Seven pens, 1 to 7; E erases; Shift for straight lines.', '用七支筆畫畫或者標註。1 至 7 揀筆，E 係擦膠，Shift 畫直線。筆跡只留喺呢部電腦。', '七支筆，1 至 7 揀，E 擦，Shift 直線。'],
  'tab.reset': ['Codex reset meter', 'Codex resets', 'Codex 重置計', 'Codex 重置錶'],
  'rm.lead': ['When Codex limits reset, from codex-reset.com, an independent community tracker. Not tied to OpenAI or Codex. This app cannot see your plan or use, so your own reset times are the ones you type here; they stay on this computer.', 'Codex resets, from a community tracker. Your own times stay on this PC.', 'Codex 限額幾時重置，資料來自獨立社群追蹤網站 codex-reset.com，同 OpenAI 或 Codex 無關。呢個程式睇唔到你嘅方案同用量，所以你自己嘅重置時間由你輸入，只留喺呢部電腦。', 'Codex 幾時重置，社群估計。你自己啲時間只留喺本機。'],
  'rm.since': ['Since the last global reset', 'Since last reset', '距離上次全面重置', '上次重置至今'],
  'rm.5h': ['Your 5-hour reset', 'Your 5 hours', '你嘅 5 小時重置', '你嘅 5 粒鐘'],
  'rm.week': ['Your weekly reset', 'Your week', '你嘅每週重置', '你嘅一個禮拜'],
  'rm.chance': ['Chance of a reset (estimate)', 'Reset chance (estimate)', '重置機會（估計）', '重置機會（估）'],
  'rm.c24': ['Within 24 hours', '24 h', '24 小時內', '24 粒鐘'],
  'rm.c48': ['Within 48 hours', '48 h', '48 小時內', '48 粒鐘'],
  'rm.guess': ['A community guess, not OpenAI\'s word. A rising chance is not a reset.', 'Community guess, not OpenAI.', '社群估計，唔係 OpenAI 講嘅。機會升唔等於重置。', '社群估，唔係官方。'],
  'rm.credit': ['Data: codex-reset.com', 'Data: codex-reset.com', '資料：codex-reset.com', '資料：codex-reset.com'],
  'rm.read': ['Read {when}', 'Read {when}', '讀取時間：{when}', '{when} 讀'],
  'rm.lastKnown': ['Last known, {when}. The source cannot be reached right now.', 'Last known ({when}); source away.', '最後已知（{when}）。暫時連唔到資料來源。', '最後已知（{when}），連唔到。'],
  'rm.none': ['Nothing read yet.', 'Nothing yet.', '未有讀取。', '未有。'],
  'rm.try': ['Try again', 'Retry', '再試', '再試'],
  'rm.typed': ['Set the time Codex shows you', 'Set time', '輸入 Codex 顯示嘅時間', '設時間'],
  'rm.startNow': ['My 5 hours start now', '5 h start now', '我嘅 5 小時而家開始', '5 粒鐘而家開始'],
  'rm.passed': ['Should be full again. Type the next reset time.', 'Should be full again.', '應該已經回復。請輸入下次重置時間。', '應該回復咗。'],
  'rm.clear': ['Clear my times', 'Clear', '清除我嘅時間', '清'],
  'rm.off': ['Read from codex-reset.com (it sees your internet address)', 'Read from codex-reset.com', '從 codex-reset.com 讀取（佢會見到你嘅網絡地址）', '從 codex-reset.com 讀'],
  'rm.updates': ['Updates', 'Updates', '更新', '更新'],
  'rm.filter': ['Filter updates (regex)', 'Filter (regex)', '篩選更新（正規表示式）', '篩選（regex）'],
  'rm.notify': ['Notify me about new updates', 'Notify me', '有新更新時通知我', '通知我'],
  'rm.new': ['New on codex-reset.com: {what}', 'New: {what}', 'codex-reset.com 新消息：{what}', '新：{what}'],
  'rm.k.reset': ['Reset', 'Reset', '重置', '重置'], 'rm.k.banked': ['Banked reset', 'Banked', '儲起嘅重置', '儲起'], 'rm.k.boost': ['Boost', 'Boost', '加量', '加量'],
  'rm.k.unlock': ['Unlock', 'Unlock', '解鎖', '解鎖'], 'rm.k.credits': ['Credits', 'Credits', '額度', '額度'], 'rm.k.note': ['Note', 'Note', '備註', '備註'],
  'tab.tools': ['Tools', 'Tools', '工具', '工具'],
  'b64.title': ['Base64 toolkit', 'Base64 toolkit', 'Base64 工具', 'Base64 工具'],
  'b64.lead': ['Encode and decode text, files and data: URLs on this computer. Nothing is uploaded.', 'Base64 for text, files and data: URLs. All local.', '喺呢部電腦將文字、檔案同 data: 網址編碼同解碼，唔會上載。', '本機搞掂 Base64，唔上載。'],
  'b64.text': ['Text', 'Text', '文字', '文字'],
  'b64.file': ['File', 'File', '檔案', '檔案'],
  'b64.data': ['data: URL', 'data: URL', 'data: 網址', 'data: 網址'],
  'b64.encode': ['Encode', 'Encode', '編碼', '編碼'],
  'b64.decode': ['Decode', 'Decode', '解碼', '解碼'],
  'b64.variant': ['Variant', 'Variant', '格式', '格式'],
  'b64.standard': ['Standard', 'Standard', '標準', '標準'],
  'b64.url': ['URL-safe', 'URL-safe', 'URL 安全', 'URL 安全'],
  'b64.mime': ['MIME (76 per line)', 'MIME', 'MIME（每行 76）', 'MIME'],
  'b64.pad': ['Padding (=)', 'Padding', '補位（=）', '補位'],
  'b64.strict': ['Strict decoding', 'Strict', '嚴格解碼', '嚴格'],
  'b64.encoding': ['Text encoding', 'Encoding', '文字編碼', '編碼'],
  'b64.input': ['Input', 'Input', '輸入', '輸入'],
  'b64.output': ['Output', 'Output', '輸出', '輸出'],
  'b64.copy': ['Copy output', 'Copy', '複製輸出', '複製'],
  'b64.copied': ['Copied.', 'Copied!', '複製咗。', '複製咗！'],
  'b64.error': ['Not valid Base64 at character {offset}: {why}.', 'Bad at {offset}: {why}.', '第 {offset} 個字元唔係有效 Base64：{why}。', '第 {offset} 個字出事：{why}。'],
  'b64.pick': ['Choose a file', 'Pick a file', '揀檔案', '揀檔'],
  'b64.progress': ['{done} of {total} MB', '{done}/{total} MB', '{total} MB 入面 {done} MB', '{done}/{total} MB'],
  'b64.pause': ['Pause', 'Pause', '暫停', '暫停'],
  'b64.resume': ['Resume', 'Resume', '繼續', '繼續'],
  'b64.cancel': ['Cancel', 'Cancel', '取消', '取消'],
  'b64.verified': ['Round trip verified: SHA-256 {hash} matches.', 'Verified, SHA-256 matches.', '來回驗證成功：SHA-256 {hash} 一致。', '驗證咗，SHA-256 一樣。'],
  'b64.mismatch': ['Round trip failed: the decoded file does not match.', 'Round trip failed.', '來回驗證失敗：解碼出嚟唔一樣。', '驗證失敗。'],
  'b64.save': ['Save {name}', 'Save {name}', '儲存 {name}', '儲存 {name}'],
  'b64.detected': ['Detected type: {type} · {size} bytes', '{type} · {size} bytes', '偵測到類型：{type} · {size} 位元組', '{type} · {size} 位元組'],
  'dm.title': ['GitHub Actions is disabled', 'GitHub Actions is off', 'GitHub Actions 停用咗', 'GitHub Actions 閂咗'],
  'dm.account': ['Account', 'Account', '帳戶', '帳戶'],
  'dm.scope': ['Disabled for', 'Off for', '停用範圍', '範圍'],
  'dm.scope.user': ['a user', 'a user', '一個用戶', '用戶'],
  'dm.scope.organization': ['an organization', 'an organization', '一個機構', '機構'],
  'dm.scope.repository': ['a repository', 'a repository', '一個儲存庫', '儲存庫'],
  'dm.scope.account': ['this account', 'this account', '呢個帳戶', '呢個帳戶'],
  'dm.said': ['GitHub said', 'GitHub said', 'GitHub 話', 'GitHub 話'],
  'dm.doing': ['What was happening', 'Was doing', '當時做緊', '當時做緊'],
  'dm.fix': ['Builds and update notices pause until Actions is turned back on, often after a billing or spending limit is fixed.', 'Builds wait until Actions is back on, often a billing fix.', 'Actions 重新開返之前，建置同更新通知會暫停，通常係要處理帳單或者花費上限。', '要開返 Actions 先有建置，通常係帳單問題。'],
  'dm.settings': ['Open Actions settings', 'Open settings', '打開 Actions 設定', '開設定'],
  'dm.billing': ['Open billing', 'Billing', '打開帳單', '帳單'],
  'dm.dismiss': ['Dismiss', 'Dismiss', '關閉', '閂咗佢'],
  'folder.title': ['Where Host keeps its files', 'Folders', 'Host 檔案放喺邊', '資料夾'],
  'folder.save': ['Save folder (.env and compose files)', 'Save folder', '儲存資料夾（.env 同 compose 檔）', '儲存資料夾'],
  'folder.profile': ['Profile folder (window settings)', 'Profile folder', '設定檔資料夾（視窗設定）', '設定檔資料夾'],
  'folder.default': ['Default: {dir}', 'Default: {dir}', '預設：{dir}', '預設：{dir}'],
  'folder.data': ['GitLab\'s own data stays in Docker volumes and is not moved.', 'GitLab data stays in Docker volumes.', 'GitLab 自己嘅資料留喺 Docker volume，唔會搬。', 'GitLab 資料留喺 Docker。'],
  'folder.change': ['Choose another folder', 'Change', '揀第二個資料夾', '轉'],
  'folder.reset': ['Back to the default folder', 'Reset', '返去預設資料夾', '重設'],
  'folder.how': ['Copy my current files there (keeps the old folder until you delete it)', 'Copy my files', '將而家啲檔案複製過去（舊資料夾會保留）', '複製過去'],
  'folder.fresh': ['Start fresh there', 'Start fresh', '喺嗰度重新開始', '重新開始'],
  'folder.moving': ['Copying {done} of {total} files…', 'Copying {done}/{total}…', '複製緊 {done}/{total} 個檔…', '複製緊 {done}/{total}…'],
  'folder.done': ['Now using {dir}. The old folder {old} is still there; you can delete it.', 'Now using {dir}. Old one kept.', '而家用緊 {dir}。舊資料夾 {old} 仲喺度，可以自己刪。', '轉咗去 {dir}。'],
  'folder.err.busy': ['Wait for the running action to finish first.', 'Wait for the current action.', '等而家個動作做完先。', '等陣先。'],
  'folder.err.same': ['That is already the save folder.', 'Already using it.', '已經係呢個資料夾。', '一樣嘅。'],
  'folder.err.nested': ['Pick a folder that is not inside, or around, the current one.', 'Not inside the current one.', '唔可以揀而家資料夾裏面或者外面包住佢嘅位置。', '唔好揀裏面。'],
  'folder.err.install-folder': ['Pick a folder outside the app\'s install folder, which updates replace.', 'Not the install folder.', '唔可以揀 app 安裝資料夾，更新會覆蓋。', '唔好揀安裝資料夾。'],
  'folder.err.not-empty': ['That folder has other files in it. Pick an empty folder.', 'Pick an empty folder.', '嗰個資料夾有其他檔案，揀個空嘅。', '揀個空嘅。'],
  'folder.err.verify': ['The copy did not check out, so nothing was switched.', 'Copy check failed; nothing switched.', '複製驗證唔通過，所以冇轉。', '驗證失敗，冇轉。'],
  'folder.err.io': ['That folder could not be written to.', 'Cannot write there.', '嗰個資料夾寫唔到。', '寫唔到。'],
  'tab.faq': ['Questions', 'FAQ', '常見問題', '常見問題'],
  'faq.title': ['Frequently asked questions', 'Quick answers', '常見問題', '快問快答'],
  'faq.missing': ['The questions were not included in this build.', 'No questions in this build.', '呢個版本冇包問題。', '呢版冇問題喎。'],
  'tab.changelog': ['Changelog', 'Changelog', '更新紀錄', '更新紀錄'],
  'group.host': ['Host', 'Host', '主機', '主機'],
  'group.app': ['App', 'App', '程式', '程式'],
  'strip.openEvery': ['Open every tab', 'Open every tab', '打開全部分頁', '打開全部分頁'],
  'strip.filter': ['Filter tabs', 'Filter tabs', '篩選分頁', '篩選分頁'],
  'strip.closeMatching': ['Close tabs containing text', 'Close tabs containing text', '關閉包含文字嘅分頁', '關閉包含文字嘅分頁'],
  'strip.closeOthers': ['Close tabs not containing text', 'Close tabs not containing text', '關閉唔包含文字嘅分頁', '關閉唔包含文字嘅分頁'],
  'strip.preview': ['These tabs will close ({n}). Pinned tabs stay.', 'Waving goodbye to {n} tabs. Pinned ones stay put.', '會關閉 {n} 個分頁，釘住嘅唔郁。', '同 {n} 個分頁講拜拜，釘住嘅照留。'],
  'strip.nothing': ['No unpinned tab matches.', 'Nobody matches. The tabs are safe.', '冇未釘住嘅分頁符合。', '冇分頁中招，安全晒。'],
  'strip.confirmClose': ['Close them', 'Close them', '關閉', '關閉'],
  'strip.cancel': ['Cancel', 'Never mind', '取消', '算吧'],
  'tab.close': ['Close {name} tab', 'Close {name} tab', '關閉 {name} 分頁', '關閉 {name} 分頁'],
  'tab.pin': ['Pin', 'Pin', '釘住', '釘住'],
  'tab.unpin': ['Unpin', 'Unpin', '取消釘住', '取消釘住'],
  'ov.title': ['Your GitLab host', 'Your very own GitLab clubhouse', '你嘅 GitLab 主機', '你自己嘅 GitLab 會所'],
  'ov.lead': [
    'One click starts Material GitLab in Docker on this PC and makes it reachable from your network.',
    'One click and GitLab is up in Docker, open to every device on your network.',
    '撳一下就喺呢部電腦用 Docker 開 Material GitLab，同一網絡嘅裝置都入得到。',
    '撳一下，GitLab 就喺 Docker 開工，全屋裝置都入得到。',
  ],
  'ov.start': ['Start GitLab', 'Start GitLab', '開啟 GitLab', '開工'],
  'ov.stop': ['Stop GitLab', 'Stop GitLab', '停止 GitLab', '收工'],
  'ov.open': ['Open GitLab', 'Open GitLab', '打開 GitLab', '入去睇睇'],
  'ov.check': ['Check health', 'Check health', '檢查狀態', '睇下佢精唔精神'],
  'ov.cancel': ['Cancel', 'Cancel', '取消', '唔做住'],
  'ov.docker': ['Docker', 'Docker', 'Docker', 'Docker'],
  'ov.container': ['Container', 'Container', '容器', '容器'],
  'ov.address': ['Address', 'Address', '網址', '網址'],
  'ov.unknown': ['Not checked yet', 'Not checked yet', '未檢查', '未檢查'],
  'ov.noAddress': ['Appears once GitLab is running', 'Shows up once GitLab wakes up', 'GitLab 開咗之後會顯示', 'GitLab 起身之後就見到'],
  'ov.openDisabled': ['Open is available once health reports an address.', 'Open unlocks once there is an address to open.', '檢查到網址之後先可以打開。', '有網址先打得開。'],
  'ov.busy': ['Running: {action}', 'Busy with: {action}', '執行緊：{action}', '忙緊：{action}'],
  'ov.windowsOnly': ['Hosting runs on Windows. This window is showing a preview on {platform}.', 'Hosting needs Windows; on {platform} this is look but do not touch.', '只可以喺 Windows 主機運行，而家喺 {platform} 只係預覽。', '要 Windows 先開到工，{platform} 淨係睇得。'],
  'ov.firstStart': ['First start can take 5 to 15 minutes while the image downloads and GitLab configures itself.', 'First start takes 5 to 15 minutes: download, unpack, configure, then coffee.', '第一次開啟要 5 至 15 分鐘下載同設定。', '第一次要等 5 至 15 分鐘，沖杯奶茶先。'],
  'ov.next': ['What is next: {step}', 'Next up: {step}', '下一步：{step}', '跟住：{step}'],
  'next.setup': ['finish the setup wizard', 'finish the setup wizard', '完成設定精靈', '完成設定精靈'],
  'next.start': ['start GitLab', 'press Start', '開啟 GitLab', '撳開工'],
  'next.open': ['open GitLab and sign in', 'open GitLab and sign in', '打開 GitLab 登入', '入去登入'],
  'consent.title': ['Before the first start', 'Quick check before we start', '第一次開啟之前', '開工前問兩句'],
  'consent.docker': [
    'If Docker Desktop is missing, install it with winget. Windows shows its own administrator prompt; you approve it there.',
    'If Docker Desktop is missing, fetch it with winget. Windows asks for admin approval itself; you click yes there.',
    '如果冇 Docker Desktop，就用 winget 安裝。Windows 會自己問管理員批准，你喺嗰度確認。',
    '冇 Docker Desktop 就用 winget 裝，Windows 會自己彈出問管理員，你自己撳。',
  ],
  'consent.firewall': [
    'Allow the HTTP and SSH ports through Windows Firewall so other devices on the network can connect.',
    'Open the two ports in Windows Firewall so phones and laptops on the network can visit.',
    '喺 Windows 防火牆開放 HTTP 同 SSH 埠，等網絡上其他裝置連得到。',
    '喺防火牆開兩個埠，等手機同電腦都入得嚟。',
  ],
  'consent.note': [
    'Unticked steps are skipped and logged. Nothing here deletes data or volumes.',
    'Untick to skip; the log says what was skipped. Nothing deletes data or volumes.',
    '冇剔嘅步驟會跳過並記錄。呢度唔會刪除任何資料或者 volume。',
    '唔剔就跳過，記錄會寫低。唔會刪任何資料。',
  ],
  'setup.title': ['Set up your host', 'Set up your host', '設定你嘅主機', '設定你嘅主機'],
  'setup.step': ['Step {n} of {total}', 'Step {n} of {total}', '第 {n} 步，共 {total} 步', '第 {n} 步，共 {total} 步'],
  'setup.s1': ['What happens', 'What happens', '會做咩', '會做咩'],
  'setup.where': ['Where should GitLab live?', 'Where should GitLab live?', 'GitLab 應該放喺邊？', 'GitLab 住邊好？'],
  'setup.docker': ['On this PC, in Docker', 'Right here, in Docker', '喺呢部電腦，用 Docker', '就喺度，用 Docker'],
  'setup.docker.body': ['Runs GitLab in a container next to your other apps. Start, stop and update in one click.', 'A container on this PC. One click to start, stop or update.', '喺容器入面行 GitLab，一撳就開、停同更新。', '一個容器，一撳搞掂。'],
  'setup.appliance': ['On its own machine, as an appliance', 'Its own machine, as an appliance', '獨立機器，用一體機映像', '自己一部機，一體機'],
  'setup.appliance.body': ['A bootable disk image with GitLab built in, for a spare PC, a USB stick or a virtual machine.', 'Bootable image with GitLab inside, for a spare PC, USB stick or VM.', '內置 GitLab 嘅開機映像，用喺後備電腦、USB 手指或者虛擬機。', '有齊 GitLab 嘅開機映像，USB 或者虛擬機都得。'],
  'setup.appliance.steps': ['Download material-gitlab-appliance.qcow2 for a virtual machine, or material-gitlab-appliance.img.zst for a USB stick. Check it against APPLIANCE-SHA256SUMS.txt, then boot it; the console shows the address to open.', 'Grab the .qcow2 for a VM or the .img.zst for USB, check the SHA-256, boot it, and open the address on its screen.', '虛擬機下載 material-gitlab-appliance.qcow2，USB 下載 material-gitlab-appliance.img.zst。用 APPLIANCE-SHA256SUMS.txt 核對，然後開機，畫面會顯示網址。', '虛擬機要 .qcow2，USB 要 .img.zst，核對 SHA-256，開機，跟住畫面個網址去。'],
  'setup.kind': ['Where will it run?', 'Where will it run?', '喺邊度運行？', '擺喺邊？'],
  'setup.kind.usb': ['USB stick or spare PC (.img.zst)', 'USB stick (.img.zst)', 'USB 手指或者後備電腦（.img.zst）', 'USB（.img.zst）'],
  'setup.kind.vm': ['Virtual machine (.qcow2)', 'VM (.qcow2)', '虛擬機（.qcow2）', '虛擬機（.qcow2）'],
  'setup.flow.download': ['Download both image parts from the appliance release', 'Download the 2 parts', '喺一體機版本下載兩個映像部分', '落載兩個部分'],
  'setup.flow.join': ['If the file comes in .part-00 and .part-01 pieces, join them into one file (a smaller image is one file already)', 'Join .part pieces if there are any', '如果檔案分成 .part-00 同 .part-01，就將佢哋合併成一個檔案（細啲嘅映像本身已經係一個檔案）', '有 .part 就合併'],
  'setup.flow.check': ['Check the SHA-256 against APPLIANCE-SHA256SUMS.txt', 'Check the SHA-256', '用 APPLIANCE-SHA256SUMS.txt 核對 SHA-256', '核對 SHA-256'],
  'setup.flow.usb': ['Write it to the USB stick (this wipes the stick)', 'Write it to the stick (wipes it)', '寫入 USB 手指（會清除手指內容）', '寫入 USB（會清晒）'],
  'setup.flow.vm': ['Make a virtual machine with it as the disk (Hyper-V or QEMU)', 'Use it as a VM disk', '用佢做虛擬機嘅磁碟（Hyper-V 或 QEMU）', '用嚟做虛擬機磁碟'],
  'setup.flow.boot': ['Boot it and open the address shown on its screen', 'Boot it and open the address on screen', '開機，然後打開畫面顯示嘅網址', '開機，跟畫面網址去'],
  'setup.flow.copy': ['Copy', 'Copy', '複製', '抄'],
  'setup.appliance.get': ['Get the appliance image', 'Get the appliance image', '下載一體機映像', '攞一體機映像'],
  'setup.appliance.back': ['Use Docker on this PC instead', 'Actually, Docker on this PC', '改用呢部電腦嘅 Docker', '都係用 Docker 啦'],
  'setup.s1.body': [
    'This app runs the Material GitLab container with Docker Desktop. Your settings and data live in {dir} and in Docker volumes, so updates and restarts keep them.',
    'This app runs Material GitLab in Docker Desktop. Settings live in {dir}, data lives in Docker volumes, and both survive updates.',
    '呢個程式用 Docker Desktop 運行 Material GitLab 容器。設定放喺 {dir}，資料放喺 Docker volume，更新同重開都會保留。',
    '程式用 Docker Desktop 跑 Material GitLab。設定喺 {dir}，資料喺 Docker volume，更新都唔會唔見。',
  ],
  'setup.s2': ['Permissions', 'Permissions', '權限', '權限'],
  'setup.s3': ['Start', 'Start', '開啟', '開工'],
  'setup.s3.body': ['Start GitLab now. You can follow progress here and in Logs.', 'Start GitLab now and watch it boot here or in Logs.', '而家開啟 GitLab，可以喺呢度或者記錄睇進度。', '而家開工，喺度或者記錄睇住佢起身。'],
  'setup.s4': ['Done', 'Done', '完成', '搞掂'],
  'setup.owner': ['The first account, root, owns this GitLab: it is the administrator, and it creates every other account and group.', 'root is the first account and owns this GitLab: admin, and it makes everyone else.', '第一個帳戶 root 就係呢個 GitLab 嘅擁有人：佢係管理員，其他帳戶同群組都由佢開。', '第一個帳戶 root 就係老闆：管理員，其他人都係佢開。'],
  'setup.s4.body': ['GitLab is set up. Open it and sign in as root; the first password is in your GitLab data folder, never shown here.', 'All set. Open GitLab and sign in as root; the first password stays in your GitLab data folder, never in this window.', '設定完成。打開 GitLab 用 root 登入；第一次密碼喺 GitLab 資料夾，呢度唔會顯示。', '搞掂！打開 GitLab 用 root 登入，第一次密碼喺資料夾，呢度唔會出。'],
  'setup.back': ['Back', 'Back', '上一步', '上一步'],
  'setup.next': ['Next', 'Next', '下一步', '下一步'],
  'setup.skip': ['Skip for now', 'Skip for now', '暫時跳過', '遲啲先'],
  'setup.finish': ['Open the workspace', 'Open the workspace', '打開工作區', '入去開工'],
  'setup.resume': ['Your place is saved; you can leave and come back.', 'Your place is saved; wander off and come back any time.', '進度已儲存，走開再返嚟都得。', '進度記住咗，行開陣都得。'],
  'setup.needsRun': ['Start needs to finish successfully before Next.', 'Start has to finish first.', '要成功開啟先可以下一步。', '要開到工先可以下一步。'],
  'logs.title': ['Logs', 'Logs', '記錄', '記錄'],
  'logs.search': ['Search the log', 'Search the log', '搜尋記錄', '搜尋記錄'],
  'logs.regex': ['Regex', 'Regex', '正則', '正則'],
  'logs.builder': ['Regex builder', 'Regex builder', '正則工具', '正則工具'],
  'logs.fetch': ['Fetch container log', 'Fetch container log', '攞容器記錄', '攞容器記錄'],
  'logs.export': ['Export log', 'Export log', '匯出記錄', '匯出記錄'],
  'logs.clear': ['Clear view', 'Clear view', '清除畫面', '清除畫面'],
  'logs.empty': ['Nothing logged yet. Start GitLab or fetch the container log.', 'Quiet so far. Start GitLab or fetch the container log.', '未有記錄。開啟 GitLab 或者攞容器記錄。', '靜英英。開工或者攞容器記錄。'],
  'logs.matches': ['{n} matching lines', '{n} matching lines', '{n} 行符合', '{n} 行符合'],
  'logs.badRegex': ['That pattern is not valid: {why}', 'The pattern tripped over itself: {why}', '呢個 pattern 唔啱：{why}', 'pattern 跌親：{why}'],
  'logs.exportNote': ['Exports UTF-8 plain text with the lines currently shown.', 'Exports UTF-8 plain text of what you see.', '匯出而家顯示嘅行，UTF-8 純文字。', '匯出你見到嘅嘢，UTF-8 純文字。'],
  'rx.title': ['Build a pattern', 'Build a pattern', '砌 pattern', '砌 pattern'],
  'rx.test': ['Test text', 'Test text', '測試文字', '測試文字'],
  'rx.use': ['Use this pattern', 'Use this pattern', '用呢個', '用呢個'],
  'rx.flags': ['Ignore case', 'Ignore case', '唔理大細階', '唔理大細階'],
  'set.title': ['Host settings', 'Host settings', '主機設定', '主機設定'],
  'set.lead': ['These go into the .env file next to the compose file. Restart GitLab after saving.', 'Saved to .env beside the compose file. Restart GitLab to apply.', '會寫入 compose 旁邊嘅 .env，儲存後要重開 GitLab。', '寫入 .env，儲存之後重開 GitLab 先生效。'],
  'set.noEnv': ['The .env file is created by the first start with this PC\'s network address. Start GitLab once, then edit it here.', 'The first start writes .env with this PC\'s network address. Start once, then tweak here.', '第一次開啟會用呢部電腦嘅網絡地址建立 .env，開咗一次再嚟改。', '第一次開工會整好 .env，之後先嚟改。'],
  'set.hostname': ['Hostname or address', 'Hostname or address', '主機名或者地址', '主機名或者地址'],
  'set.hostname.info': ['The name or IP other devices type to reach GitLab. It becomes GitLab\'s external URL.', 'What phones and laptops type to reach GitLab; GitLab uses it in every link.', '其他裝置用嚟連 GitLab 嘅名或者 IP，會成為 GitLab 嘅外部網址。', '其他裝置打嚟入 GitLab 嘅名，所有連結都用佢。'],
  'set.httpPort': ['HTTP port', 'HTTP port', 'HTTP 埠', 'HTTP 埠'],
  'set.httpPort.info': ['The port on this PC that serves the GitLab web page, 1024 to 65535.', 'Where the web page lives on this PC, 1024 to 65535.', '呢部電腦提供 GitLab 網頁嘅埠，1024 至 65535。', '網頁住喺邊個埠，1024 至 65535。'],
  'set.sshPort': ['SSH port', 'SSH port', 'SSH 埠', 'SSH 埠'],
  'set.sshPort.info': ['The port for git over SSH, 1024 to 65535, different from the HTTP port.', 'Port for git over SSH; must differ from HTTP.', 'git over SSH 用嘅埠，要同 HTTP 唔同。', 'SSH 用嘅埠，唔可以同 HTTP 撞。'],
  'set.memory': ['Memory limit (GB)', 'Memory limit (GB)', '記憶體上限 (GB)', '記憶體上限 (GB)'],
  'set.memory.info': ['The most memory the container may use, 4 to 256 GB. GitLab needs at least 4.', 'Memory ceiling for the container, 4 to 256 GB. GitLab wants at least 4.', '容器最多用幾多記憶體，4 至 256 GB，GitLab 最少要 4。', '容器食幾多記憶體，最少 4 GB。'],
  'set.cpus': ['CPU limit (cores)', 'CPU limit (cores)', 'CPU 上限 (核心)', 'CPU 上限 (核心)'],
  'set.cpus.info': ['The most CPU cores the container may use, 1 to 64.', 'How many cores GitLab may borrow, 1 to 64.', '容器最多用幾多核心，1 至 64。', 'GitLab 可以借幾多核心，1 至 64。'],
  'set.save': ['Save settings', 'Save settings', '儲存設定', '儲存設定'],
  'set.saved': ['Saved. Stop and start GitLab to apply.', 'Saved. Stop and start GitLab to apply.', '已儲存，停咗再開 GitLab 先生效。', '儲存咗，停咗再開就生效。'],
  'set.invalid': ['Check the highlighted fields.', 'A few fields need another look.', '請檢查標示咗嘅欄位。', '有幾格要再睇下。'],
  'set.fromFile': ['Value from your .env file', 'Value from your .env file', '數值來自你嘅 .env', '數值來自你嘅 .env'],
  'set.openFolder': ['Open host folder', 'Open host folder', '打開主機資料夾', '打開主機資料夾'],
  'err.hostname': ['Use letters, digits, dots and hyphens, starting and ending with a letter or digit.', 'Letters, digits, dots and hyphens only, no edge punctuation.', '只可以用字母、數字、點同連字號，頭尾要係字母或數字。', '只准字母、數字、點同連字號。'],
  'err.port': ['Use a whole number from 1024 to 65535.', 'Pick a whole number from 1024 to 65535.', '請用 1024 至 65535 嘅整數。', '揀 1024 至 65535 嘅整數。'],
  'err.samePorts': ['HTTP and SSH need different ports.', 'HTTP and SSH cannot share a port.', 'HTTP 同 SSH 要用唔同嘅埠。', 'HTTP 同 SSH 唔可以共用埠。'],
  'err.memory': ['Use a whole number from 4 to 256.', 'Pick a whole number from 4 to 256.', '請用 4 至 256 嘅整數。', '揀 4 至 256 嘅整數。'],
  'err.cpus': ['Use a whole number from 1 to 64.', 'Pick a whole number from 1 to 64.', '請用 1 至 64 嘅整數。', '揀 1 至 64 嘅整數。'],
  'pref.title': ['Preferences', 'Preferences', '偏好', '偏好'],
  'pref.search': ['Search settings', 'Search settings', '搜尋設定', '搜尋設定'],
  'pref.lang': ['Language', 'Language', '語言', '語言'],
  'pref.lang.info': ['Shows the window in English, Hong Kong Cantonese, or both side by side.', 'English, Hong Kong Cantonese, or both at once.', '用英文、廣東話，或者兩樣一齊顯示。', '英文、廣東話或者兩樣齊。'],
  'pref.funnyEn': ['English funny level', 'English funny level', '英文搞笑程度', '英文搞笑程度'],
  'pref.funnyYue': ['Cantonese funny level', 'Cantonese funny level', '廣東話搞笑程度', '廣東話搞笑程度'],
  'pref.funny.info': ['1 is fully serious, 5 is most playful. Playful wording starts at 3. It changes the voice of every message, including errors and warnings, never the facts.', '1 is all business, 5 is full play. From 3 up, messages (errors and warnings too) get playful wording; facts never change.', '1 係完全認真，5 係最搞笑，3 或以上用搞笑字眼，包括錯誤同警告，事實唔會變。', '1 好正經，5 最搞笑，3 起就變搞笑，事實唔變。'],
  'pref.name': ['Window name', 'Window name', '視窗名稱', '視窗名稱'],
  'pref.name.info': ['Changes only the name shown in this window. The installed app, its data folder and update feed keep their real name.', 'Renames the title only; the installed app, data folder and updates keep the real name.', '只改視窗顯示嘅名，安裝、資料夾同更新都用返真名。', '淨係改標題，真身唔變。'],
  'pref.adhd': ['Focus helpers', 'Focus helpers', '專注小幫手', '專注小幫手'],
  'pref.adhd.focus': ['Focus view: dim everything except the current tab', 'Focus view: dim everything except the current tab', '專注模式：淡化目前分頁以外嘅嘢', '專注模式：淡化目前分頁以外嘅嘢'],
  'pref.adhd.lowStim': ['Lower stimulation: calmer colours, no motion', 'Lower stimulation: calmer colours, no motion', '低刺激：柔和顏色，冇動畫', '低刺激：柔和顏色，冇動畫'],
  'pref.adhd.timer': ['Show elapsed time', 'Show elapsed time', '顯示經過時間', '顯示經過時間'],
  'pref.adhd.next': ['Show one "what is next" prompt', 'Show one "what is next" prompt', '顯示「下一步」提示', '顯示「下一步」提示'],
  'pref.adhd.info': ['Each helper is separate and off by default. Turn on only the ones you like.', 'All separate, all off by default. Pick and mix.', '每個都獨立，預設關閉，鍾意邊個開邊個。', '逐個揀，預設全關。'],
  'pref.a11y': ['Accessibility', 'Accessibility', '無障礙', '無障礙'],
  'pref.a11y.contrast': ['High contrast', 'High contrast', '高對比', '高對比'],
  'pref.a11y.large': ['Larger click targets', 'Larger click targets', '較大點擊範圍', '較大點擊範圍'],
  'pref.a11y.motion': ['Reduce motion', 'Reduce motion', '減少動畫', '減少動畫'],
  'pref.a11y.ring': ['Always show focus ring', 'Always show focus ring', '永遠顯示焦點框', '永遠顯示焦點框'],
  'pref.a11y.info': ['These apply to the whole window immediately and are remembered.', 'They apply to the whole window right away and stick.', '即時套用到成個視窗，會記住。', '即刻生效，會記住。'],
  'pref.export': ['Export preferences', 'Export preferences', '匯出偏好', '匯出偏好'],
  'pref.import': ['Import preferences', 'Import preferences', '匯入偏好', '匯入偏好'],
  'pref.exportNote': ['Exports JSON (UTF-8) with every preference. Host settings stay in .env and are not included.', 'JSON (UTF-8) of every preference; .env host settings are not included.', '匯出所有偏好嘅 JSON (UTF-8)，.env 主機設定唔包括。', '匯出偏好 JSON，.env 唔包。'],
  'pref.default': ['Using the shipped default', 'Using the shipped default', '用緊預設值', '用緊預設值'],
  'pref.user': ['Set by you', 'Set by you', '你設定嘅', '你設定嘅'],
  'pref.none': ['No setting matches.', 'No setting matches.', '冇設定符合。', '冇設定符合。'],
  'ap.title': ['Appearance', 'Appearance', '外觀', '外觀'],
  'ap.theme': ['Theme', 'Theme', '主題', '主題'],
  'ap.theme.info': ['Light, dark, or follow Windows.', 'Light, dark, or whatever Windows says.', '淺色、深色或者跟 Windows。', '淺、深或者跟 Windows。'],
  'ap.system': ['System', 'System', '跟系統', '跟系統'],
  'ap.light': ['Light', 'Light', '淺色', '淺色'],
  'ap.dark': ['Dark', 'Dark', '深色', '深色'],
  'ap.density': ['Density', 'Density', '密度', '密度'],
  'ap.density.info': ['Compact tightens spacing so more fits on screen.', 'Compact squeezes more onto the screen.', '緊湊會收窄間距，顯示更多。', '緊湊啲，塞多啲。'],
  'ap.comfortable': ['Comfortable', 'Comfortable', '舒適', '舒適'],
  'ap.compact': ['Compact', 'Compact', '緊湊', '緊湊'],
  'ap.seed': ['Accent colour', 'Accent colour', '主色', '主色'],
  'ap.seed.info': ['Pick any colour; buttons, highlights and the tab strip follow it. The values below translate it between formats.', 'Pick any colour and the window follows. Below, the same colour in every format.', '揀任何顏色，按鈕同分頁會跟住變，下面有唔同格式。', '揀隻色，全個視窗跟住變。'],
  'ap.font': ['Text size', 'Text size', '字體大小', '字體大小'],
  'ap.font.info': ['Scales all text from 85% to 140%. The preview shows it live.', 'Scales text from 85% to 140%, with a live preview.', '由 85% 至 140% 縮放所有文字，即時預覽。', '85% 至 140%，即睇即知。'],
  'ap.preview': ['The quick brown fox pushes to main. 敏捷嘅狐狸推送咗。', 'The quick brown fox pushes to main. 敏捷嘅狐狸推送咗。', 'The quick brown fox pushes to main. 敏捷嘅狐狸推送咗。', 'The quick brown fox pushes to main. 敏捷嘅狐狸推送咗。'],
  'ap.reset': ['Reset appearance', 'Reset appearance', '重設外觀', '重設外觀'],
  'ap.undo': ['Undo', 'Undo', '復原', '復原'],
  'ap.preset': ['Export preset', 'Export preset', '匯出預設', '匯出預設'],
  'ch.title': ['Changelog', 'Changelog', '更新紀錄', '更新紀錄'],
  'ch.search': ['Search the changelog', 'Search the changelog', '搜尋更新紀錄', '搜尋更新紀錄'],
  'ch.from': ['From date', 'From date', '由日期', '由日期'],
  'ch.commit': ['View commit', 'View commit', '睇 commit', '睇 commit'],
  'ch.none': ['No entry matches.', 'No entry matches.', '冇紀錄符合。', '冇紀錄符合。'],
  'up.ready': [
    'Version {v} is ready. The package is unsigned; its SHA-1 matched the release index. Restart to update.',
    'Version {v} is downloaded and checked. Unsigned package, SHA-1 matched. Restart when you are ready.',
    '{v} 版已經準備好。安裝包冇簽署，SHA-1 同發佈索引吻合。重開就會更新。',
    '{v} 版下載好晒，冇簽署但 SHA-1 對得上，得閒重開就得。',
  ],
  'up.restart': ['Restart to update', 'Restart to update', '重開更新', '重開更新'],
  'up.later': ['Later', 'Later', '遲啲', '遲啲'],
  'up.check': ['Check for updates', 'Check for updates', '檢查更新', '檢查更新'],
  'up.current': ['You have the newest version.', 'Already the newest version.', '已經係最新版本。', '已經最新。'],
  'up.unavailable': ['Could not check for updates right now ({why}). The app keeps working.', 'Update check did not get through ({why}). Everything else still works.', '暫時檢查唔到更新（{why}），程式照用得。', '檢查唔到更新（{why}），照用冇問題。'],
  'run.ok': ['{action} finished.', '{action} finished. Nice.', '{action} 完成。', '{action} 搞掂。'],
  'run.fail': ['{action} failed with exit code {code}. See Logs for the exact step.', '{action} hit a snag (exit {code}). Logs shows exactly where.', '{action} 失敗，退出碼 {code}，詳情睇記錄。', '{action} 撞板（退出碼 {code}），記錄有晒。'],
  'run.busy': ['Another action is still running. Wait for it or cancel it.', 'Something is already running. Let it finish or cancel it.', '仲有其他動作執行緊，等佢完或者取消。', '仲做緊嘢，等陣或者取消。'],
  'run.platform': ['Hosting needs Windows.', 'Hosting needs Windows.', '要 Windows 先可以運行。', '要 Windows 先得。'],
  'run.cancelled': ['Cancelled. Docker keeps what it already finished; nothing was deleted.', 'Cancelled. Docker keeps what it already did; nothing deleted.', '已取消。Docker 保留已完成嘅部分，冇刪除任何嘢。', '取消咗，冇刪嘢。'],
  'act.start': ['Start', 'Start', '開啟', '開工'],
  'act.stop': ['Stop', 'Stop', '停止', '收工'],
  'act.health': ['Health check', 'Health check', '狀態檢查', '健康檢查'],
  'act.status': ['Status', 'Status', '狀況', '狀況'],
  'act.logs': ['Container log', 'Container log', '容器記錄', '容器記錄'],
  'dim.title': ['Dim sum break', 'Surprise dim sum!', '點心時間', '驚喜點心！'],
  'dim.close': ['Dismiss dim sum', 'Dismiss dim sum', '收起點心', '收起點心'],
  'dim.noImage': ['Photo unavailable offline', 'Photo stayed at the tea house', '離線睇唔到相', '相留咗喺茶樓'],
  'toast.close': ['Dismiss', 'Dismiss', '關閉', '關閉'],
  'pal.placeholder': ['Type a command, tab or setting', 'Type a command, tab or setting', '輸入指令、分頁或者設定', '輸入指令、分頁或者設定'],
  'pal.none': ['Nothing matches.', 'Nothing matches.', '冇嘢符合。', '冇嘢符合。'],
  'pal.label': ['Command palette', 'Command palette', '指令面板', '指令面板'],
  'info': ['About this setting', 'About this setting', '關於呢個設定', '關於呢個設定'],
};

function pick(entry: Entry, which: 'en' | 'yue'): string {
  if (which === 'en') return prefs.funnyEn >= 3 ? entry[1] : entry[0];
  return prefs.funnyYue >= 3 ? entry[3] : entry[2];
}
// ---- Personal vocabulary (applied to every string t() returns) ------------------------------
let vocabRules: Array<[RegExp, string]> = [];
const escapeRx = (x: string) => x.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
function compileVocabulary(entries: Record<string, string>): Array<[RegExp, string]> {
  // Longest phrases first, whole words only, any case.
  return Object.keys(entries).filter((k) => k !== 'private vocabulary').sort((a, b) => b.length - a.length)
    .map((k) => [new RegExp(`(?<![\\p{L}\\p{N}])${escapeRx(k)}(?![\\p{L}\\p{N}])`, 'giu'), entries[k]] as [RegExp, string]);
}
function applyWording(text: string, rules = vocabRules): string {
  let out = text;
  for (const [rx, to] of rules) out = out.replace(rx, (m) => (/^\p{Lu}/u.test(m) && /^\p{Ll}/u.test(to) ? to[0].toUpperCase() + to.slice(1) : to));
  return out;
}

function t(key: string, vars: Record<string, string | number> = {}): string {
  return applyWording(tRaw(key, vars));
}
function tRaw(key: string, vars: Record<string, string | number> = {}): string {
  const entry = S[key];
  if (!entry) return key;
  const fill = (s: string) => s.replace(/\{(\w+)\}/g, (_m, k) => String(vars[k] ?? ''));
  if (prefs.lang === 'en') return fill(pick(entry, 'en'));
  if (prefs.lang === 'yue') return fill(pick(entry, 'yue'));
  const en = fill(pick(entry, 'en'));
  const yue = fill(pick(entry, 'yue'));
  return en === yue ? en : `${en} · ${yue}`;
}

// ---- Tiny DOM helpers ----------------------------------------------------------------------
type Child = Node | string | null | undefined | false;
function h<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  attrs: Record<string, unknown> = {},
  ...children: Child[]
): HTMLElementTagNameMap[K] {
  const el = document.createElement(tag);
  for (const [key, value] of Object.entries(attrs)) {
    if (value === undefined || value === null || value === false) continue;
    if (key.startsWith('on') && typeof value === 'function') el.addEventListener(key.slice(2), value as EventListener);
    else if (key === 'class') el.className = String(value);
    // The page's CSP forbids style attributes; setting the style object is allowed.
    else if (key === 'style') el.style.cssText = String(value);
    else if (key === 'value') (el as HTMLInputElement).value = String(value);
    else if (key === 'checked') (el as HTMLInputElement).checked = Boolean(value);
    else if (value === true) el.setAttribute(key, '');
    else el.setAttribute(key, String(value));
  }
  for (const child of children) {
    if (child === null || child === undefined || child === false) continue;
    el.append(typeof child === 'string' ? document.createTextNode(child) : child);
  }
  return el;
}
const $ = <T extends HTMLElement = HTMLElement>(sel: string) => document.querySelector(sel) as T;

// ---- Toasts --------------------------------------------------------------------------------
function toast(message: string, kind: 'info' | 'ok' | 'error' = 'info'): void {
  const box = $('#toasts');
  const item = h(
    'div',
    { class: `toast toast--${kind}` },
    h('span', {}, message),
    h('button', { type: 'button', class: 'icon-btn', 'aria-label': t('toast.close'), onclick: () => item.remove() }, '×'),
  );
  box.append(item);
  setTimeout(() => item.remove(), kind === 'error' ? 12000 : 6000);
}

// ---- State ---------------------------------------------------------------------------------
const state = {
  info: null as AppInfo | null,
  health: null as Health | null,
  running: null as Action | null,
  queue: [] as Array<{ action: Action; consent: boolean }>,
  failures: [] as Array<{ action: Action; at: string; code: string }>,
  cancelling: false,
  log: [] as string[],
  logFilter: '',
  settings: null as { exists: boolean; value?: HostSettings } | null,
  settingsErrors: [] as string[],
  setupRan: false,
  startedAt: Date.now(),
  update: { state: 'idle' } as UpdateState,
  building: { state: 'none' } as Building,
  maximized: false,
  appearanceUndo: [] as Array<Pick<Prefs, 'theme' | 'density' | 'seed' | 'fontScale'>>,
};

// ---- Icons --------------------------------------------------------------------------------
// Material Symbols Rounded, filled, 24 px (Apache License 2.0, google/material-design-icons).
const ICONS = {
  close: 'M480-424 284-228q-11 11-28 11t-28-11q-11-11-11-28t11-28l196-196-196-196q-11-11-11-28t11-28q11-11 28-11t28 11l196 196 196-196q11-11 28-11t28 11q11 11 11 28t-11 28L536-480l196 196q11 11 11 28t-11 28q-11 11-28 11t-28-11L480-424Z',
  crop_square: 'M200-120q-33 0-56.5-23.5T120-200v-560q0-33 23.5-56.5T200-840h560q33 0 56.5 23.5T840-760v560q0 33-23.5 56.5T760-120H200Z',
  help: 'M478-240q21 0 35.5-14.5T528-290q0-21-14.5-35.5T478-340q-21 0-35.5 14.5T428-290q0 21 14.5 35.5T478-240Zm2 160q-83 0-156-31.5T197-197q-54-54-85.5-127T80-480q0-83 31.5-156T197-763q54-54 127-85.5T480-880q83 0 156 31.5T763-763q54 54 85.5 127T880-480q0 83-31.5 156T763-197q-54 54-127 85.5T480-80Zm4-572q25 0 43.5 16t18.5 40q0 22-13.5 39T502-525q-23 20-40.5 44T444-427q0 14 10.5 23.5T479-394q15 0 25.5-10t13.5-25q4-21 18-37.5t30-31.5q23-22 39.5-48t16.5-58q0-51-41.5-83.5T484-720q-38 0-72.5 16T359-655q-7 12-4.5 25.5T368-609q14 8 29 5t25-17q11-15 27.5-23t34.5-8Z',
  history: 'M480-120q-126 0-223-76.5T131-392q-4-15 6-27.5t27-14.5q16-2 29 6t18 24q24 90 99 147t170 57q117 0 198.5-81.5T760-480q0-117-81.5-198.5T480-760q-69 0-129 32t-101 88h70q17 0 28.5 11.5T360-600q0 17-11.5 28.5T320-560H160q-17 0-28.5-11.5T120-600v-160q0-17 11.5-28.5T160-800q17 0 28.5 11.5T200-760v54q51-64 124.5-99T480-840q75 0 140.5 28.5t114 77q48.5 48.5 77 114T840-480q0 75-28.5 140.5t-77 114q-48.5 48.5-114 77T480-120Zm40-376 100 100q11 11 11 28t-11 28q-11 11-28 11t-28-11L452-452q-6-6-9-13.5t-3-15.5v-159q0-17 11.5-28.5T480-680q17 0 28.5 11.5T520-640v144Z',
  home: 'M160-200v-360q0-19 8.5-36t23.5-28l240-180q21-16 48-16t48 16l240 180q15 11 23.5 28t8.5 36v360q0 33-23.5 56.5T720-120H600q-17 0-28.5-11.5T560-160v-200q0-17-11.5-28.5T520-400h-80q-17 0-28.5 11.5T400-360v200q0 17-11.5 28.5T360-120H240q-33 0-56.5-23.5T160-200Z',
  keep: 'M640-760v280l68 68q6 6 9 13.5t3 15.5v23q0 17-11.5 28.5T680-320H520v223q0 8-3 15.5T508-68l-14 14q-6 6-14 6t-14-6l-14-14q-6-6-9-13.5T440-97v-223H280q-17 0-28.5-11.5T240-360v-23q0-8 3-15.5t9-13.5l68-68v-280q-17 0-28.5-11.5T280-800q0-17 11.5-28.5T320-840h320q17 0 28.5 11.5T680-800q0 17-11.5 28.5T640-760Z',
  push_pin: 'm16 12 2 2v2h-5v6l-1 1-1-1v-6H6v-2l2-2V5H7V3h10v2h-1Z',
  receipt_long: 'M240-80q-50 0-85-35t-35-85v-80q0-17 11.5-28.5T160-320h80v-536q0-7 6-9.5t11 2.5l29 29q6 6 14 6t14-6l32-32q6-6 14-6t14 6l32 32q6 6 14 6t14-6l32-32q6-6 14-6t14 6l32 32q6 6 14 6t14-6l32-32q6-6 14-6t14 6l32 32q6 6 14 6t14-6l32-32q6-6 14-6t14 6l32 32q6 6 14 6t14-6l29-29q5-5 11-2.5t6 9.5v656q0 50-35 85t-85 35H240Zm480-80q17 0 28.5-11.5T760-200v-560H320v440h320q17 0 28.5 11.5T680-280v80q0 17 11.5 28.5T720-160ZM400-680h160q17 0 28.5 11.5T600-640q0 17-11.5 28.5T560-600H400q-17 0-28.5-11.5T360-640q0-17 11.5-28.5T400-680Zm0 120h160q17 0 28.5 11.5T600-520q0 17-11.5 28.5T560-480H400q-17 0-28.5-11.5T360-520q0-17 11.5-28.5T400-560Zm280-40q-17 0-28.5-11.5T640-640q0-17 11.5-28.5T680-680q17 0 28.5 11.5T720-640q0 17-11.5 28.5T680-600Zm0 120q-17 0-28.5-11.5T640-520q0-17 11.5-28.5T680-560q17 0 28.5 11.5T720-520q0 17-11.5 28.5T680-480Z',
  handyman: 'M754-81q-8 0-15-2.5T726-92L522-296q-6-6-8.5-13t-2.5-15q0-8 2.5-15t8.5-13l85-85q6-6 13-8.5t15-2.5q8 0 15 2.5t13 8.5l204 204q6 6 8.5 13t2.5 15q0 8-2.5 15t-8.5 13l-85 85q-6 6-13 8.5T754-81Zm-549 1q-8 0-15.5-3T176-92l-84-84q-6-6-9-13.5T80-205q0-8 3-15t9-13l212-212h85l34-34-165-165h-57L80-765l113-113 121 121v57l165 165 116-116-43-43 56-56H495l-28-28 142-142 28 28v113l56-56 142 142q17 17 26 38.5t9 45.5q0 24-9 46t-26 39l-85-85-56 56-42-42-207 207v84L233-92q-6 6-13 9t-15 3Z',
  quiz: 'M560-360q17 0 29.5-12.5T602-402q0-17-12.5-29.5T560-444q-17 0-29.5 12.5T518-402q0 17 12.5 29.5T560-360Zm0-128q11 0 20.5-8t11.5-21q2-12 8.5-22t23.5-27q30-30 40-48.5t10-43.5q0-45-31.5-73.5T560-760q-33 0-60 15t-43 43q-6 10-1 21t17 16q11 5 21.5 1t17.5-14q9-13 21-19.5t27-6.5q24 0 39 13.5t15 36.5q0 14-8 26.5T578-596q-29 25-37 38.5T531-518q-1 12 7.5 21t21.5 9ZM320-240q-33 0-56.5-23.5T240-320v-480q0-33 23.5-56.5T320-880h480q33 0 56.5 23.5T880-800v480q0 33-23.5 56.5T800-240H320ZM160-80q-33 0-56.5-23.5T80-160v-520q0-17 11.5-28.5T120-720q17 0 28.5 11.5T160-680v520h520q17 0 28.5 11.5T720-120q0 17-11.5 28.5T680-80H160Z',
  menu_book: 'M520-278q44-21 88.5-31.5T700-320q36 0 70.5 6t69.5 18v-396q-33-14-68.5-21t-71.5-7q-47 0-93 12t-87 36v394Zm-40 97q-14 0-26.5-3.5T430-194q-39-23-82-34.5T260-240q-42 0-82.5 11T100-198q-21 11-40.5-1T40-234v-482q0-11 5.5-21T62-752q47-23 96.5-35.5T260-800q58 0 113.5 15T480-740q51-30 106.5-45T700-800q52 0 101.5 12.5T898-752q11 5 16.5 15t5.5 21v482q0 23-19.5 35t-40.5 1q-37-20-77.5-31T700-240q-45 0-88 11.5T530-194q-11 6-23.5 9.5T480-181Zm80-428q0-9 6.5-18.5T581-640q29-10 58-15t61-5q20 0 39.5 2.5T778-651q9 2 15.5 10t6.5 18q0 17-11 25t-28 4q-14-3-29.5-4.5T700-600q-26 0-51 5t-48 13q-18 7-29.5-1T560-609Zm0 220q0-9 6.5-18.5T581-420q29-10 58-15t61-5q20 0 39.5 2.5T778-431q9 2 15.5 10t6.5 18q0 17-11 25t-28 4q-14-3-29.5-4.5T700-380q-26 0-51 4.5T601-363q-18 7-29.5-.5T560-389Zm0-110q0-9 6.5-18.5T581-530q29-10 58-15t61-5q20 0 39.5 2.5T778-541q9 2 15.5 10t6.5 18q0 17-11 25t-28 4q-14-3-29.5-4.5T700-490q-26 0-51 5t-48 13q-18 7-29.5-1T560-499Z',
  remove: 'M240-440q-17 0-28.5-11.5T200-480q0-17 11.5-28.5T240-520h480q17 0 28.5 11.5T760-480q0 17-11.5 28.5T720-440H240Z',
  rocket_launch: 'M245-474q26-66 62.5-127T390-716l-52-11q-20-4-39 2t-33 20L140-579q-15 15-11.5 36t23.5 29l93 40Zm588-390q-106-5-201.5 41T461-702q-48 48-84.5 104T313-480q-5 13-5 26.5t10 23.5l125 125q10 10 23.5 10t26.5-5q62-27 118-63.5T715-448q75-75 121-170.5T877-820q0-8-4-16t-10-14q-6-6-14-10t-16-4ZM579-566q-23-23-23-56.5t23-56.5q23-23 56.5-23t56.5 23q23 23 23 56.5T692-566q-23 23-56.5 23T579-566Zm-92 334 40 93q8 20 29 24t36-11l126-126q14-14 20-33.5t2-39.5l-10-52q-55 46-115.5 82.5T487-232Zm-325-86q35-35 85-35.5t85 34.5q35 35 35 85t-35 85q-48 48-113.5 57T87-74q9-66 18.5-131.5T162-318Z',
  search: 'M380-320q-109 0-184.5-75.5T120-580q0-109 75.5-184.5T380-840q109 0 184.5 75.5T640-580q0 44-14 83t-38 69l224 224q11 11 11 28t-11 28q-11 11-28 11t-28-11L532-372q-30 24-69 38t-83 14Zm0-80q75 0 127.5-52.5T560-580q0-75-52.5-127.5T380-760q-75 0-127.5 52.5T200-580q0 75 52.5 127.5T380-400Z',
  tune: 'M480-120q-17 0-28.5-11.5T440-160v-160q0-17 11.5-28.5T480-360q17 0 28.5 11.5T520-320v40h280q17 0 28.5 11.5T840-240q0 17-11.5 28.5T800-200H520v40q0 17-11.5 28.5T480-120Zm-320-80q-17 0-28.5-11.5T120-240q0-17 11.5-28.5T160-280h160q17 0 28.5 11.5T360-240q0 17-11.5 28.5T320-200H160Zm160-160q-17 0-28.5-11.5T280-400v-40H160q-17 0-28.5-11.5T120-480q0-17 11.5-28.5T160-520h120v-40q0-17 11.5-28.5T320-600q17 0 28.5 11.5T360-560v160q0 17-11.5 28.5T320-360Zm160-80q-17 0-28.5-11.5T440-480q0-17 11.5-28.5T480-520h320q17 0 28.5 11.5T840-480q0 17-11.5 28.5T800-440H480Zm160-160q-17 0-28.5-11.5T600-640v-160q0-17 11.5-28.5T640-840q17 0 28.5 11.5T680-800v40h120q17 0 28.5 11.5T840-720q0 17-11.5 28.5T800-680H680v40q0 17-11.5 28.5T640-600Zm-480-80q-17 0-28.5-11.5T120-720q0-17 11.5-28.5T160-760h320q17 0 28.5 11.5T520-720q0 17-11.5 28.5T480-680H160Z',
};
const iconSvg = (path: string, cls = 'tab__icon') => `<svg class="${cls}" viewBox="0 -960 960 960" aria-hidden="true"><path d="${path}" /></svg>`;

// ---- Tabs ----------------------------------------------------------------------------------
type TabDef = { id: string; group: 'host' | 'app'; icon: string; render: () => HTMLElement };
const TABS: TabDef[] = [
  { id: 'overview', group: 'host', icon: ICONS.home, render: renderOverview },
  { id: 'setup', group: 'host', icon: ICONS.rocket_launch, render: renderSetup },
  { id: 'logs', group: 'host', icon: ICONS.receipt_long, render: renderLogs },
  { id: 'confusion', group: 'host', icon: ICONS.help, render: renderConfusion },
  { id: 'settings', group: 'app', icon: ICONS.tune, render: renderSettingsArea },
  { id: 'tools', group: 'app', icon: ICONS.handyman, render: renderTools },
  { id: 'reset', group: 'app', icon: ICONS.history, render: renderResetMeter },
  { id: 'docs', group: 'app', icon: ICONS.menu_book, render: renderDocs },
  { id: 'faq', group: 'app', icon: ICONS.quiz, render: renderFaq },
  { id: 'changelog', group: 'app', icon: ICONS.history, render: renderChangelog },
];
const ALL_IDS = TABS.map((tab) => tab.id);

// Host settings, Preferences and Appearance were three tabs; they are now groups inside one Settings tab.
type SettingsPage = 'host' | 'preferences' | 'appearance';
const SETTINGS_PAGE_KEY = 'material-gitlab-host.settings-page.v1';
let settingsPage: SettingsPage = (['host', 'preferences', 'appearance'] as const).find((page) => page === localStorage.getItem(SETTINGS_PAGE_KEY)) ?? 'host';
const MERGED_INTO_SETTINGS: Record<string, SettingsPage> = { preferences: 'preferences', appearance: 'appearance' };

function reconcileTabs(): void {
  const tabs = prefs.tabs;
  if (MERGED_INTO_SETTINGS[tabs.active]) { settingsPage = MERGED_INTO_SETTINGS[tabs.active]; tabs.active = 'settings'; }
  // Fresh install: everything open in page order. Update: only never-seen tabs open.
  const known = new Set(tabs.seen);
  tabs.order = [...tabs.order.filter((id) => ALL_IDS.includes(id)), ...ALL_IDS.filter((id) => !tabs.order.includes(id))];
  tabs.closed = tabs.closed.filter((id) => ALL_IDS.includes(id) && known.has(id));
  tabs.seen = [...ALL_IDS];
  tabs.pinned = tabs.pinned.filter((id) => ALL_IDS.includes(id));
  if (!openTabs().includes(tabs.active)) tabs.active = openTabs()[0] || 'overview';
  save();
}
function openTabs(): string[] {
  return prefs.tabs.order.filter((id) => !prefs.tabs.closed.includes(id));
}
function tabLabel(id: string): string {
  return t(`tab.${id}`);
}
function activate(id: string, focusSelector?: string): void {
  const [base, page] = id.split(':');
  if (typeof rmWant === 'function') rmWant(base === 'reset');
  if (MERGED_INTO_SETTINGS[base] || base === 'settings') {
    settingsPage = MERGED_INTO_SETTINGS[base] ?? ((page as SettingsPage) || settingsPage);
    try { localStorage.setItem(SETTINGS_PAGE_KEY, settingsPage); } catch { /* storage blocked */ }
    id = 'settings';
  }
  if (prefs.tabs.closed.includes(id)) prefs.tabs.closed = prefs.tabs.closed.filter((x) => x !== id);
  prefs.tabs.active = id;
  save();
  render();
  if (focusSelector) {
    const el = document.querySelector<HTMLElement>(focusSelector);
    if (el) {
      el.scrollIntoView({ block: 'center', behavior: prefs.a11y.reduceMotion ? 'auto' : 'smooth' });
      el.focus();
      el.classList.add('teleported');
      setTimeout(() => el.classList.remove('teleported'), 1600);
    }
  } else {
    $('#main').focus();
  }
}
function closeTab(id: string): void {
  if (!prefs.tabs.closed.includes(id)) prefs.tabs.closed.push(id);
  const open = openTabs();
  if (prefs.tabs.active === id) prefs.tabs.active = open[0] || '';
  save();
  render();
}
function moveTab(id: string, delta: number): void {
  const order = prefs.tabs.order;
  const i = order.indexOf(id);
  const j = i + delta;
  if (i < 0 || j < 0 || j >= order.length) return;
  [order[i], order[j]] = [order[j], order[i]];
  save();
  render();
  document.querySelector<HTMLElement>(`[data-tab="${id}"]`)?.focus();
}

let stripFilter = '';
let bulk: { mode: 'containing' | 'notContaining'; text: string } | null = null;

function renderStrip(): void {
  const strip = $('#strip');
  strip.replaceChildren();
  const filterInput = h('input', {
    type: 'search',
    class: 'strip__filter',
    placeholder: t('strip.filter'),
    'aria-label': t('strip.filter'),
    value: stripFilter,
    oninput: (e: Event) => {
      stripFilter = (e.target as HTMLInputElement).value;
      renderStripList();
    },
  });
  const list = h('div', { class: 'strip__list', role: 'tablist', 'aria-orientation': 'vertical', id: 'strip-list' });
  const tools = h(
    'div',
    { class: 'strip__tools' },
    h('button', { type: 'button', class: 'text-btn', id: 'open-every', onclick: () => { prefs.tabs.closed = []; save(); render(); } }, t('strip.openEvery')),
    h('button', { type: 'button', class: 'text-btn', onclick: () => { bulk = { mode: 'containing', text: stripFilter }; renderStrip(); } }, t('strip.closeMatching')),
    h('button', { type: 'button', class: 'text-btn', onclick: () => { bulk = { mode: 'notContaining', text: stripFilter }; renderStrip(); } }, t('strip.closeOthers')),
  );
  strip.append(filterInput, list);
  const dim = renderDimSum();
  if (dim) strip.append(dim);
  strip.append(tools);
  if (bulk) strip.append(renderBulkPreview());
  renderStripList();
}

function bulkTargets(): string[] {
  if (!bulk) return [];
  const needle = bulk.text.trim().toLowerCase();
  return openTabs().filter((id) => {
    if (prefs.tabs.pinned.includes(id)) return false;
    const has = needle !== '' && tabLabel(id).toLowerCase().includes(needle);
    return bulk!.mode === 'containing' ? has : !has;
  });
}

function renderBulkPreview(): HTMLElement {
  const box = h('div', { class: 'bulk', role: 'group', 'aria-label': t(bulk!.mode === 'containing' ? 'strip.closeMatching' : 'strip.closeOthers') });
  const input = h('input', {
    type: 'text',
    value: bulk!.text,
    'aria-label': t('strip.filter'),
    oninput: (e: Event) => {
      bulk!.text = (e.target as HTMLInputElement).value;
      const next = renderBulkPreview();
      box.replaceWith(next);
      (next.querySelector('input') as HTMLInputElement).focus();
      const field = next.querySelector('input') as HTMLInputElement;
      field.setSelectionRange(field.value.length, field.value.length);
    },
  });
  const targets = bulkTargets();
  box.append(
    input,
    h('p', { class: 'muted' }, targets.length ? t('strip.preview', { n: targets.length }) : t('strip.nothing')),
    h('ul', {}, ...targets.map((id) => h('li', {}, tabLabel(id)))),
    h(
      'div',
      { class: 'row' },
      h('button', { type: 'button', class: 'text-btn', onclick: () => { bulk = null; renderStrip(); } }, t('strip.cancel')),
      h('button', {
        type: 'button',
        class: 'tonal-btn',
        disabled: targets.length === 0,
        onclick: () => {
          targets.forEach((id) => { if (!prefs.tabs.closed.includes(id)) prefs.tabs.closed.push(id); });
          if (!openTabs().includes(prefs.tabs.active)) prefs.tabs.active = openTabs()[0] || '';
          bulk = null;
          save();
          render();
        },
      }, t('strip.confirmClose')),
    ),
  );
  return box;
}

function renderStripList(): void {
  const list = $('#strip-list');
  list.replaceChildren();
  const needle = stripFilter.trim().toLowerCase();
  const pinned = prefs.tabs.order.filter((id) => prefs.tabs.pinned.includes(id));
  const rest = prefs.tabs.order.filter((id) => !prefs.tabs.pinned.includes(id));
  const sections: Array<[string, string[]]> = [
    ['pinned', pinned],
    ['host', rest.filter((id) => TABS.find((x) => x.id === id)!.group === 'host')],
    ['app', rest.filter((id) => TABS.find((x) => x.id === id)!.group === 'app')],
  ];
  for (const [group, ids] of sections) {
    const visible = ids.filter((id) => !prefs.tabs.closed.includes(id) && (!needle || tabLabel(id).toLowerCase().includes(needle)));
    if (!visible.length) continue;
    if (group !== 'pinned') list.append(h('div', { class: `strip__group strip__group--${group}`, role: 'presentation' }, t(`group.${group}`)));
    for (const id of visible) {
      const def = TABS.find((x) => x.id === id)!;
      const active = prefs.tabs.active === id;
      const isPinned = prefs.tabs.pinned.includes(id);
      const tab = h(
        'div',
        { class: `tab${active ? ' tab--active' : ''}${isPinned ? ' tab--pinned' : ''}` },
        h(
          'button',
          {
            type: 'button',
            role: 'tab',
            class: 'tab__main',
            'data-tab': id,
            'aria-selected': active ? 'true' : 'false',
            'aria-controls': 'main',
            tabindex: active ? '0' : '-1',
            onclick: () => activate(id),
            onkeydown: (e: KeyboardEvent) => onTabKey(e, id),
            oncontextmenu: (e: MouseEvent) => {
              e.preventDefault();
              openTabMenu(id, e.clientX, e.clientY);
            },
          },
          h('span', { class: 'tab__icon-wrap', 'aria-hidden': 'true' }),
          h('span', { class: 'tab__label' }, tabLabel(id)),
        ),
        h('button', {
          type: 'button',
          class: 'tab__pin icon-btn',
          'aria-label': `${isPinned ? t('tab.unpin') : t('tab.pin')}: ${tabLabel(id)}`,
          'aria-pressed': isPinned ? 'true' : 'false',
          'aria-keyshortcuts': 'Control+P',
          onclick: () => togglePin(id),
        }),
        isPinned
          ? null
          : h('button', {
              type: 'button',
              class: 'tab__close icon-btn',
              'aria-label': t('tab.close', { name: tabLabel(id) }),
              'aria-keyshortcuts': 'Delete',
              onclick: () => closeTab(id),
            }, '×'),
      );
      (tab.querySelector('.tab__pin') as HTMLElement).innerHTML =
        iconSvg(ICONS.keep, 'pin__icon');
      (tab.querySelector('.tab__icon-wrap') as HTMLElement).innerHTML =
        iconSvg(def.icon);
      list.append(tab);
    }
  }
}

function togglePin(id: string): void {
  const pins = prefs.tabs.pinned;
  prefs.tabs.pinned = pins.includes(id) ? pins.filter((x) => x !== id) : [...pins, id];
  save();
  renderStrip();
  document.querySelector<HTMLElement>(`[data-tab="${id}"]`)?.focus();
}

function onTabKey(e: KeyboardEvent, id: string): void {
  const ids = [...document.querySelectorAll<HTMLElement>('[data-tab]')].map((el) => el.dataset.tab as string);
  const i = ids.indexOf(id);
  if (e.altKey && (e.key === 'ArrowUp' || e.key === 'ArrowDown')) {
    e.preventDefault();
    moveTab(id, e.key === 'ArrowUp' ? -1 : 1);
    return;
  }
  if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
    e.preventDefault();
    const next = ids[(i + (e.key === 'ArrowDown' ? 1 : ids.length - 1)) % ids.length];
    document.querySelector<HTMLElement>(`[data-tab="${next}"]`)?.focus();
  } else if (e.key === 'Home' || e.key === 'End') {
    e.preventDefault();
    document.querySelector<HTMLElement>(`[data-tab="${ids[e.key === 'Home' ? 0 : ids.length - 1]}"]`)?.focus();
  } else if (e.key === 'ContextMenu' || (e.shiftKey && e.key === 'F10')) {
    e.preventDefault();
    const r = (e.target as HTMLElement).getBoundingClientRect();
    openTabMenu(id, r.right, r.top);
  } else {
    const cmd = TAB_COMMANDS.find((c) => c.shortcut && keyMatches(e, c.shortcut) && c.enabled(id));
    if (cmd) { e.preventDefault(); cmd.run(id); }
  }
}

// ---- Tab commands: one table drives the keyboard bindings and the right-click menu ---------
type Shortcut = { key: string; ctrl?: boolean; alt?: boolean; shift?: boolean };
type TabCommand = { id: string; label: (id: string) => string; shortcut?: Shortcut; enabled: (id: string) => boolean; run: (id: string) => void };
const KEY_NAMES: Record<string, string> = { ArrowUp: '↑', ArrowDown: '↓', Delete: 'Del', Enter: 'Enter' };
function keyMatches(e: KeyboardEvent, s: Shortcut): boolean {
  return e.key.toLowerCase() === s.key.toLowerCase() && !!e.ctrlKey === !!s.ctrl && !!e.altKey === !!s.alt && !!e.shiftKey === !!s.shift;
}
/** Shown text in the platform's own notation (Windows style; this app ships for Windows). */
function shortcutText(s: Shortcut): string {
  return [s.ctrl ? 'Ctrl' : '', s.alt ? 'Alt' : '', s.shift ? 'Shift' : '', KEY_NAMES[s.key] ?? s.key.toUpperCase()].filter(Boolean).join('+');
}
/** The same binding in the ARIA aria-keyshortcuts form. */
function shortcutAria(s: Shortcut): string {
  return [s.ctrl ? 'Control' : '', s.alt ? 'Alt' : '', s.shift ? 'Shift' : '', s.key.length === 1 ? s.key.toUpperCase() : s.key].filter(Boolean).join('+');
}
const TAB_COMMANDS: TabCommand[] = [
  { id: 'open', label: () => t('menu.open'), shortcut: { key: 'Enter' }, enabled: () => true, run: (id) => activate(id) },
  { id: 'pin', label: (id) => (prefs.tabs.pinned.includes(id) ? t('tab.unpin') : t('tab.pin')), shortcut: { key: 'p', ctrl: true }, enabled: () => true, run: (id) => togglePin(id) },
  { id: 'up', label: () => t('menu.up'), shortcut: { key: 'ArrowUp', alt: true }, enabled: () => true, run: (id) => moveTab(id, -1) },
  { id: 'down', label: () => t('menu.down'), shortcut: { key: 'ArrowDown', alt: true }, enabled: () => true, run: (id) => moveTab(id, 1) },
  { id: 'close', label: (id) => t('tab.close', { name: tabLabel(id) }), shortcut: { key: 'Delete' }, enabled: (id) => !prefs.tabs.pinned.includes(id), run: (id) => { closeTab(id); document.querySelector<HTMLElement>('[data-tab]')?.focus(); } },
];
function closeTabMenu(): void { document.getElementById('tab-menu')?.remove(); }
function openTabMenu(id: string, x: number, y: number): void {
  closeTabMenu();
  const items = TAB_COMMANDS.filter((c) => c.enabled(id)).map((c) =>
    h('button', { type: 'button', role: 'menuitem', class: 'menu__item', 'data-cmd': c.id, 'aria-keyshortcuts': c.shortcut ? shortcutAria(c.shortcut) : undefined,
      onclick: () => { closeTabMenu(); c.run(id); } },
      h('span', { class: 'menu__label' }, c.label(id)),
      c.shortcut ? h('kbd', { class: 'menu__key', 'aria-hidden': 'true' }, shortcutText(c.shortcut)) : null));
  const menu = h('div', { class: 'menu', id: 'tab-menu', role: 'menu', 'aria-label': tabLabel(id), style: `left:${Math.min(x, innerWidth - 260)}px;top:${Math.min(y, innerHeight - 260)}px`,
    onkeydown: (e: KeyboardEvent) => {
      const all = [...menu.querySelectorAll<HTMLElement>('[role=menuitem]')];
      const i = all.indexOf(document.activeElement as HTMLElement);
      if (e.key === 'Escape') { e.preventDefault(); closeTabMenu(); document.querySelector<HTMLElement>(`[data-tab="${id}"]`)?.focus(); }
      else if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); all[(i + (e.key === 'ArrowDown' ? 1 : all.length - 1)) % all.length]?.focus(); }
    } }, ...items);
  document.body.append(menu);
  (menu.querySelector('[role=menuitem]') as HTMLElement | null)?.focus();
  setTimeout(() => document.addEventListener('pointerdown', (e) => { if (!menu.contains(e.target as Node)) closeTabMenu(); }, { once: true }), 0);
}

// ---- Shared bits ---------------------------------------------------------------------------
function infoButton(key: string, id: string): HTMLElement[] {
  const panelId = `${id}-info`;
  const panel = h('p', { class: 'info', id: panelId, hidden: true }, t(key));
  const button = h('button', {
    type: 'button',
    class: 'info-btn icon-btn',
    'aria-label': t('info'),
    'aria-expanded': 'false',
    'aria-controls': panelId,
    onclick: () => {
      panel.hidden = !panel.hidden;
      button.setAttribute('aria-expanded', panel.hidden ? 'false' : 'true');
    },
  }, 'i');
  return [button, panel];
}
function originNote(key: string): HTMLElement {
  return h('span', { class: 'origin' }, userSet.has(key) ? t('pref.user') : t('pref.default'));
}
function segmented(name: string, value: string, options: Array<[string, string]>, onPick: (v: string) => void, id: string): HTMLElement {
  return h(
    'div',
    { class: 'seg', role: 'radiogroup', 'aria-label': name, id },
    ...options.map(([v, label]) =>
      h('button', {
        type: 'button',
        role: 'radio',
        'aria-checked': v === value ? 'true' : 'false',
        class: v === value ? 'seg__item seg__item--on' : 'seg__item',
        onclick: () => onPick(v),
      }, label),
    ),
  );
}
function switchRow(label: string, checked: boolean, onChange: (v: boolean) => void, id: string): HTMLElement {
  return h(
    'label',
    { class: 'switch-row', for: id },
    h('span', {}, label),
    h('input', {
      type: 'checkbox',
      role: 'switch',
      id,
      class: 'switch',
      checked,
      onchange: (e: Event) => onChange((e.target as HTMLInputElement).checked),
    }),
  );
}
function actionLabel(action: Action): string {
  return t(`act.${action}`);
}

// ---- Running actions -----------------------------------------------------------------------
async function run(action: Action, consent = false): Promise<RunResult> {
  if (state.running) {
    const last = state.queue.length ? state.queue[state.queue.length - 1].action : state.running;
    if (state.running !== action && !state.queue.some((item) => item.action === action)) {
      state.queue.push({ action, consent });
      toast(t('run.queued', { action: actionLabel(action), after: actionLabel(last) }));
      playCue('queued');
      render();
    }
    return { ok: false, error: 'queued' };
  }
  state.running = action;
  state.log.push(`\n> ${actionLabel(action)} (${new Date().toLocaleTimeString()})\n`);
  render();
  const result = await host.run(action, consent);
  state.running = null;
  if (result.error === 'platform') toast(t('run.platform'), 'error');
  else if (result.error === 'busy') toast(t('run.busy'), 'error');
  else if (result.ok) toast(t('run.ok', { action: actionLabel(action) }), 'ok');
  else toast(t('run.fail', { action: actionLabel(action), code: result.code ?? '?' }), 'error');
  if (action !== 'health' && action !== 'status') playCue(result.ok ? 'ok' : 'fail');
  const wasCancelled = state.cancelling;
  state.cancelling = false;
  if (!result.ok && !wasCancelled) {
    state.failures.unshift({ action, at: new Date().toLocaleTimeString(), code: String(result.code ?? result.error ?? '?') });
    state.failures = state.failures.slice(0, 20);
  }
  if (result.health) state.health = result.health;
  if (action === 'start' && result.ok) {
    state.setupRan = true;
    await refreshInfo();
    await run('health');
    drainQueue();
    return result;
  }
  render();
  drainQueue();
  return result;
}

function drainQueue(): void {
  if (state.running) return;
  const next = state.queue.shift();
  if (next) void run(next.action, next.consent);
}
function isPending(action: Action): boolean {
  return state.running === action || state.queue.some((item) => item.action === action);
}

async function refreshInfo(): Promise<void> {
  state.info = await host.info();
  state.settings = await host.readSettings();
}

host.onOutput((payload) => {
  const { text } = payload as { text: string };
  state.log.push(text);
  if (state.log.length > 5000) state.log.splice(0, state.log.length - 5000);
  const live = document.querySelector('#live-line');
  if (live) live.textContent = lastLine();
  if (prefs.tabs.active === 'logs') renderLogLines();
});
host.onUpdate((payload) => {
  state.update = payload as UpdateState;
  renderBanner();
});
host.onMaximized((payload) => {
  state.maximized = Boolean(payload);
  const btn = document.querySelector('[data-wc="maximize"]');
  btn?.setAttribute('aria-label', state.maximized ? 'Restore' : t('window.maximize'));
});

function lastLine(): string {
  const lines = state.log.join('').split(/\r?\n/).filter((l) => l.trim());
  return lines[lines.length - 1] || '';
}
function steps(): string[] {
  return state.log
    .join('')
    .split(/\r?\n/)
    .filter((l) => l.startsWith('== '))
    .map((l) => l.slice(3));
}

// ---- Overview ------------------------------------------------------------------------------
function nextStep(): string {
  if (!prefs.setup.done) return t('next.setup');
  if (!state.health || state.health.container.indexOf('running') !== 0) return t('next.start');
  return t('next.open');
}

// ---- Update coming soon --------------------------------------------------------------------
function hhmm(iso: string): string {
  const d = new Date(iso);
  return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
}
function renderComingSoon(): HTMLElement | null {
  const b = state.building;
  if (b.state !== 'building' || state.update.state === 'ready') return null;
  const elapsed = Math.max(0, Math.round((Date.now() - Date.parse(b.startedAt)) / 60000));
  const pct = b.total ? Math.round((b.done / b.total) * 100) : 0;
  return h('section', { class: 'field soon', id: 'update-coming-soon', 'aria-labelledby': 'soon-title' },
    h('div', { class: 'field__head' }, h('h2', { id: 'soon-title' }, t('soon.title')), h('span', { class: 'chip' }, `#${b.run}`)),
    h('p', {}, t('soon.lead', { run: b.run })),
    h('div', { class: 'soon__bar', role: 'progressbar', 'aria-valuemin': 0, 'aria-valuemax': 100, 'aria-valuenow': pct, 'aria-label': t('soon.title') }, h('span', { style: `width:${pct}%` })),
    h('p', { class: 'muted small' }, t('soon.started', { time: hhmm(b.startedAt), elapsed }), ' · ', b.estimateMinutes ? t('soon.estimate', { min: b.estimateMinutes }) : t('soon.noEstimate')),
    b.title ? h('p', { class: 'muted small' }, t('soon.contains', { title: b.title })) : null,
    b.failedAt ? h('p', { class: 'note note--bad', role: 'alert' }, t('soon.failed', { step: b.failedAt })) : null,
    ...b.jobs.map((job) => h('details', { class: `soon__job soon--${job.state}`, open: job.state === 'running' || job.state === 'failed' },
      h('summary', {}, h('span', { class: 'soon__dot' }), job.name, h('span', { class: 'muted small' }, ` ${job.done}/${job.total} · ${t(`soon.step.${job.state}`)}`)),
      h('ol', { class: 'soon__steps' }, ...job.steps.map((step) => h('li', { class: `soon--${step.state}` },
        h('span', { class: 'soon__dot' }), h('span', {}, step.name), h('span', { class: 'chip' }, t(`soon.step.${step.state}`)),
        step.state === 'failed' || step.state === 'running' ? h('button', { type: 'button', class: 'text-btn', onclick: () => host.openExternal(step.url) }, t('soon.open')) : null))))),
    h('button', { type: 'button', class: 'tonal-btn', onclick: () => host.openExternal(b.url) }, t('soon.open')));
}
async function pollBuilding(): Promise<void> {
  try { state.building = await host.building(); } catch { state.building = { state: 'unknown', reason: 'ipc' }; }
  renderDisabled();
  if (prefs.tabs.active === 'overview') render();
}

// ---- Save folder choice ----------------------------------------------------------------------
const folder = { info: null as null | { current: string; default: string; profile: string }, mode: 'move' as 'move' | 'fresh', progress: '', note: '', bad: false };
async function moveFolderTo(target: string | null): Promise<void> {
  const off = host.onFolderProgress((p) => { const q = p as { done: number; total: number }; folder.progress = t('folder.moving', q); render(); });
  const r = await host.moveFolder(target, folder.mode);
  off(); folder.progress = '';
  folder.bad = !r.ok;
  folder.note = r.ok ? t('folder.done', { dir: r.folder ?? '', old: r.old ?? '' }) : t(`folder.err.${r.error ?? 'io'}`);
  playCue(r.ok ? 'ok' : 'invalid');
  folder.info = await host.folderInfo();
  await refreshInfo();
  render();
}
function renderFolderBlock(): HTMLElement {
  if (!folder.info) void host.folderInfo().then((i) => { folder.info = i; render(); });
  const i = folder.info;
  return h('div', { class: 'field folders', id: 'folder-choice' },
    h('h2', {}, t('folder.title')),
    h('p', {}, h('strong', {}, t('folder.save')), h('br', {}), h('code', {}, i?.current ?? '…')),
    i && i.current !== i.default ? h('p', { class: 'muted small' }, t('folder.default', { dir: i.default })) : null,
    segmented(t('folder.change'), folder.mode, [['move', t('folder.how')], ['fresh', t('folder.fresh')]], (v) => { folder.mode = v as 'move' | 'fresh'; render(); }, 'folder-mode'),
    h('div', { class: 'row' },
      h('button', { type: 'button', class: 'tonal-btn', id: 'folder-change', disabled: !!folder.progress, onclick: async () => { const dir = await host.pickFolder(); if (dir) await moveFolderTo(dir); } }, t('folder.change')),
      i && i.current !== i.default ? h('button', { type: 'button', class: 'text-btn', disabled: !!folder.progress, onclick: () => moveFolderTo(null) }, t('folder.reset')) : null),
    folder.progress ? h('p', { role: 'status' }, folder.progress) : null,
    folder.note ? h('p', { class: folder.bad ? 'error' : 'muted', role: folder.bad ? 'alert' : 'status' }, folder.note) : null,
    h('p', { class: 'muted small' }, t('folder.data')),
    h('p', {}, h('strong', {}, t('folder.profile')), h('br', {}), h('code', {}, i?.profile ?? '…')));
}

// ---- Quick add: the address can be set right where the window says it is missing ------------
let quickHost = '';
let quickBad = false;
function renderQuickAddress(): HTMLElement | null {
  if (!state.info || state.info.hasEnv || state.health?.address) return null;
  return h('form', { class: 'field quick-add', id: 'quick-address', novalidate: true,
    onsubmit: async (e: Event) => {
      e.preventDefault();
      // Same validation and the same stored .env value as the Host settings form.
      const current = state.settings?.value ?? { hostname: 'localhost', httpPort: 8929, sshPort: 2229, memoryGb: 10, cpus: 4 };
      const result = await host.writeSettings({ ...current, hostname: quickHost.trim() });
      quickBad = !result.ok;
      if (result.ok) { toast(t('set.saved'), 'ok'); playCue('ok'); state.settings = await host.readSettings(); await refreshInfo(); }
      else playCue('invalid');
      render();
    } },
    h('p', {}, t('quick.address')),
    h('div', { class: `row${quickBad ? ' field--bad' : ''}` },
      h('label', { class: 'visually-hidden', for: 'quick-hostname' }, t('set.hostname')),
      h('input', { type: 'text', id: 'quick-hostname', placeholder: 'gitlab.local', value: quickHost, 'aria-invalid': quickBad ? 'true' : 'false', 'aria-describedby': quickBad ? 'quick-err' : undefined, oninput: (e: Event) => { quickHost = (e.target as HTMLInputElement).value; } }),
      h('button', { type: 'submit', class: 'filled-btn' }, t('set.save'))),
    quickBad ? h('p', { class: 'error', id: 'quick-err', role: 'alert' }, t('err.hostname')) : null);
}

// ---- GitHub Actions disabled: drumroll, cymbal crash, then the account on a card ------------
let dmDismissed = '';
function drumSounds(): void {
  if (!soundAllowed()) return;
  try {
    audio ??= new AudioContext();
    const ctx = audio;
    const t0 = ctx.currentTime + 0.02;
    const noise = (at: number, len: number, peak: number, hp: number) => {
      const buf = ctx.createBuffer(1, Math.ceil(ctx.sampleRate * len), ctx.sampleRate);
      const data = buf.getChannelData(0);
      for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;
      const src = ctx.createBufferSource(); src.buffer = buf;
      const filter = ctx.createBiquadFilter(); filter.type = 'highpass'; filter.frequency.value = hp;
      const gain = ctx.createGain();
      const vol = (prefs.sound.volume / 100) * peak;
      gain.gain.setValueAtTime(vol, at); gain.gain.exponentialRampToValueAtTime(0.0001, at + len);
      src.connect(filter).connect(gain).connect(ctx.destination); src.start(at); src.stop(at + len);
    };
    // Hits speed up from 8 to 30 a second over 2.4 s, then the crash.
    let at = 0;
    while (at < 2.4) { noise(t0 + at, 0.06, 0.18 + at * 0.05, 200); at += 1 / (8 + (22 * at) / 2.4); }
    noise(t0 + 2.45, 1.6, 0.35, 3000);
  } catch { /* no audio device */ }
}
function renderDisabled(): void {
  const b = state.building;
  const host$ = document.getElementById('dm-overlay');
  if (b.state !== 'disabled' || dmDismissed === b.message) { host$?.remove(); return; }
  if (host$) return;
  const still = prefs.a11y.reduceMotion || prefs.adhd.lowStim || matchMedia('(prefers-reduced-motion: reduce)').matches;
  const card = h('div', { class: 'dm-card', role: 'alertdialog', 'aria-labelledby': 'dm-title', 'aria-describedby': 'dm-said' },
    h('h2', { id: 'dm-title' }, t('dm.title')),
    h('dl', { class: 'dm-facts' },
      h('dt', {}, t('dm.account')), h('dd', {}, b.account),
      h('dt', {}, t('dm.scope')), h('dd', {}, t(`dm.scope.${b.scope}`)),
      h('dt', {}, t('dm.said')), h('dd', { id: 'dm-said' }, b.message),
      h('dt', {}, t('dm.doing')), h('dd', {}, b.doing)),
    h('p', {}, t('dm.fix')),
    h('div', { class: 'row' },
      h('button', { type: 'button', class: 'filled-btn', onclick: () => host.openExternal(b.settingsUrl) }, t('dm.settings')),
      h('button', { type: 'button', class: 'tonal-btn', onclick: () => host.openExternal('https://github.com/settings/billing') }, t('dm.billing')),
      h('button', { type: 'button', class: 'text-btn', id: 'dm-dismiss', onclick: () => { dmDismissed = b.message; renderDisabled(); } }, t('dm.dismiss'))));
  const overlay = h('div', { class: `dm-overlay${still ? ' dm-overlay--still' : ''}`, id: 'dm-overlay' },
    h('div', { class: 'dm-drum', 'aria-hidden': 'true' }, '🥁'),
    h('div', { class: 'dm-flash', 'aria-hidden': 'true' }),
    card);
  document.body.append(overlay);
  if (!still) drumSounds();
  setTimeout(() => (document.getElementById('dm-dismiss') as HTMLElement | null)?.focus(), still ? 50 : 2900);
}

function renderOverview(): HTMLElement {
  const health = state.health;
  const isWin = state.info?.platform === 'win32';
  const busy = state.running;
  const address = health?.address || null;
  const stat = (key: string, value: string, tone: string) =>
    h('div', { class: `stat stat--${tone}` }, h('span', { class: 'stat__label' }, t(key)), h('span', { class: 'stat__value' }, value));
  const dockerTone = health?.docker === 'running' ? 'ok' : health?.docker === 'not running' ? 'bad' : 'idle';
  const containerTone = health?.container.startsWith('running') ? 'ok' : health ? 'warn' : 'idle';
  return h(
    'section',
    { class: 'page', 'aria-labelledby': 'ov-title' },
    h('h1', { id: 'ov-title' }, t('ov.title')),
    renderResetMini(),
    h('p', { class: 'lead' }, t('ov.lead')),
    !isWin && state.info ? h('p', { class: 'note' }, t('ov.windowsOnly', { platform: state.info.platform })) : null,
    prefs.adhd.next ? h('p', { class: 'next-chip', id: 'whats-next' }, t('ov.next', { step: nextStep() })) : null,
    h(
      'div',
      { class: 'stats' },
      stat('ov.docker', health ? health.docker : t('ov.unknown'), dockerTone),
      stat('ov.container', health ? health.container : t('ov.unknown'), containerTone),
      stat('ov.address', address || t('ov.noAddress'), address ? 'ok' : 'idle'),
    ),
    renderComingSoon(),
    renderQuickAddress(),
    !prefs.setup.done ? renderConsent() : null,
    h(
      'div',
      { class: 'actions' },
      h('button', {
        type: 'button',
        class: 'filled-btn big',
        id: 'start-btn',
        disabled: isPending('start'),
        'aria-describedby': 'first-start-note',
        onclick: () => run('start', prefs.setup.installDocker || prefs.setup.firewall),
      }, t('ov.start')),
      h('button', { type: 'button', class: 'tonal-btn', id: 'stop-btn', disabled: isPending('stop'), onclick: () => run('stop') }, t('ov.stop')),
      h('button', {
        type: 'button',
        class: 'tonal-btn',
        id: 'open-btn',
        disabled: !address,
        'aria-describedby': address ? undefined : 'open-why',
        onclick: () => address && host.openExternal(address),
      }, t('ov.open')),
      h('button', { type: 'button', class: 'text-btn', id: 'health-btn', disabled: isPending('health'), onclick: () => run('health') }, t('ov.check')),
    ),
    !address ? h('p', { class: 'muted small', id: 'open-why' }, t('ov.openDisabled')) : null,
    h('p', { class: 'muted small', id: 'first-start-note' }, t('ov.firstStart')),
    busy ? renderProgress(busy) : null,
  );
}

function renderConsent(): HTMLElement {
  return h(
    'fieldset',
    { class: 'consent', id: 'consent' },
    h('legend', {}, t('consent.title')),
    switchRow(t('consent.docker'), prefs.setup.installDocker, (v) => { prefs.setup.installDocker = v; save('setup.installDocker'); }, 'consent-docker'),
    switchRow(t('consent.firewall'), prefs.setup.firewall, (v) => { prefs.setup.firewall = v; save('setup.firewall'); }, 'consent-firewall'),
    h('p', { class: 'muted small' }, t('consent.note')),
  );
}

function renderProgress(action: Action): HTMLElement {
  const done = steps();
  return h(
    'div',
    { class: 'progress', role: 'group', 'aria-label': t('ov.busy', { action: actionLabel(action) }) },
    h('div', { class: 'progress__head' },
      h('span', { class: 'spinner', 'aria-hidden': 'true' }),
      h('strong', {}, t('ov.busy', { action: actionLabel(action) })),
      h('button', { type: 'button', class: 'text-btn', onclick: async () => { state.cancelling = true; if (await host.cancel()) toast(t('run.cancelled')); else state.cancelling = false; } }, t('ov.cancel')),
    ),
    done.length ? h('ol', { class: 'steps' }, ...done.map((s, i) => h('li', { class: i === done.length - 1 ? 'steps__now' : '' }, s))) : null,
    h('code', { class: 'live', id: 'live-line' }, lastLine()),
  );
}

// ---- Setup wizard --------------------------------------------------------------------------
let applianceKind: 'usb' | 'vm' = (() => { try { return localStorage.getItem('material-gitlab.setup.applianceKind') === 'vm' ? 'vm' : 'usb'; } catch { return 'usb'; } })();
function applianceJoin(): string {
  const file = applianceKind === 'usb' ? 'material-gitlab-appliance.img.zst' : 'material-gitlab-appliance.qcow2';
  return `copy /b ${file}.part-00 + ${file}.part-01 ${file}`;
}
const APPLIANCE_RELEASES = 'https://github.com/Ding-Ding-Projects/material-gitlab/releases?q=appliance&expanded=true';

function renderSetup(): HTMLElement {
  const total = 4;
  const step = Math.min(Math.max(prefs.setup.step, 0), total - 1);
  const go = (n: number) => { prefs.setup.step = n; save(); render(); $('#setup-title').focus(); };
  const titles = ['setup.s1', 'setup.s2', 'setup.s3', 'setup.s4'];
  let body: HTMLElement;
  const appliance = prefs.setup.target === 'appliance';
  const pickTarget = (target: 'docker' | 'appliance') => { prefs.setup.target = target; save('setup.target'); render(); };
  if (step === 0) body = h('div', { class: 'form' },
    h('h2', {}, t('setup.where')),
    h('div', { class: 'targets', role: 'radiogroup', 'aria-label': t('setup.where') },
      ...(['docker', 'appliance'] as const).map((target) => h('button', {
        type: 'button',
        role: 'radio',
        class: `target${prefs.setup.target === target ? ' target--on' : ''}`,
        'aria-checked': String(prefs.setup.target === target),
        id: `setup-target-${target}`,
        onclick: () => pickTarget(target),
      }, h('strong', {}, t(`setup.${target}`)), h('span', {}, t(`setup.${target}.body`))))),
    appliance
      ? h('div', { class: 'field', id: 'appliance-guide' },
        h('p', {}, t('setup.appliance.steps')),
        h('h3', {}, t('setup.kind')),
        h('div', { class: 'pills', role: 'radiogroup', 'aria-label': t('setup.kind') },
          ...(['usb', 'vm'] as const).map((kind) => h('button', { type: 'button', role: 'radio', class: `pill${applianceKind === kind ? ' pill--on' : ''}`, 'aria-checked': String(applianceKind === kind), id: `setup-kind-${kind}`, onclick: () => { applianceKind = kind; try { localStorage.setItem('material-gitlab.setup.applianceKind', kind); } catch { /* storage blocked */ } render(); } }, t(`setup.kind.${kind}`)))),
        h('ol', { class: 'appliance-flow', 'aria-label': t('setup.s1') },
          ...['setup.flow.download', 'setup.flow.join', 'setup.flow.check', applianceKind === 'usb' ? 'setup.flow.usb' : 'setup.flow.vm', 'setup.flow.boot'].map((key, i) => h('li', { style: `--i:${i}` }, h('span', { class: 'appliance-flow__n', 'aria-hidden': 'true' }, String(i + 1)), h('span', {}, t(key))))),
        h('div', { class: 'cmd-row' },
          h('code', { id: 'appliance-join' }, applianceJoin()),
          h('button', { type: 'button', class: 'text-btn', onclick: () => { void navigator.clipboard?.writeText(applianceJoin()); playCue('ok'); } }, t('setup.flow.copy'))),
        h('p', { class: 'owner-note', id: 'appliance-owner' }, t('setup.owner')),
        h('div', { class: 'actions' },
          h('button', { type: 'button', class: 'filled-btn', onclick: () => host.openExternal(APPLIANCE_RELEASES) }, t('setup.appliance.get')),
          h('button', { type: 'button', class: 'text-btn', onclick: () => pickTarget('docker') }, t('setup.appliance.back'))))
      : h('p', {}, t('setup.s1.body', { dir: state.info?.workDir || '%LOCALAPPDATA%\\MaterialGitLabHost' })));
  else if (step === 1) body = renderConsent();
  else if (step === 2) body = h('div', {},
    h('p', {}, t('setup.s3.body')),
    h('button', { type: 'button', class: 'filled-btn', disabled: isPending('start'), onclick: () => run('start', prefs.setup.installDocker || prefs.setup.firewall) }, t('ov.start')),
    state.running ? renderProgress(state.running) : null,
    !state.setupRan ? h('p', { class: 'muted small', id: 'needs-run' }, t('setup.needsRun')) : null,
  );
  else body = h('div', {}, h('p', {}, t('setup.s4.body')), h('p', { class: 'owner-note', id: 'setup-owner' }, t('setup.owner')));
  const canNext = (step !== 2 || state.setupRan) && !(step === 0 && appliance);
  return h(
    'section',
    { class: 'page wizard', 'aria-labelledby': 'setup-title' },
    h('p', { class: 'muted' }, t('setup.step', { n: step + 1, total })),
    h('ol', { class: 'wizard__dots', 'aria-hidden': 'true' }, ...titles.map((_k, i) => h('li', { class: i < step ? 'done' : i === step ? 'now' : '' }))),
    h('h1', { id: 'setup-title', tabindex: '-1' }, t(titles[step])),
    body,
    h('p', { class: 'muted small' }, t('setup.resume')),
    h(
      'div',
      { class: 'actions' },
      h('button', { type: 'button', class: 'text-btn', disabled: step === 0, onclick: () => go(step - 1) }, t('setup.back')),
      step === 2 ? h('button', { type: 'button', class: 'text-btn', onclick: () => go(3) }, t('setup.skip')) : null,
      step < total - 1
        ? h('button', { type: 'button', class: 'filled-btn', disabled: !canNext, 'aria-describedby': canNext ? undefined : 'needs-run', onclick: () => go(step + 1) }, t('setup.next'))
        : h('button', { type: 'button', class: 'filled-btn', onclick: () => { prefs.setup.done = true; save(); activate('overview'); } }, t('setup.finish')),
    ),
  );
}

// ---- Logs and regex builder ----------------------------------------------------------------
let builderOpen = false;
function compileFilter(): { test: (line: string) => boolean; error?: string } {
  const q = state.logFilter;
  if (!q) return { test: () => true };
  if (!prefs.logRegex) {
    const needle = q.toLowerCase();
    return { test: (l) => l.toLowerCase().includes(needle) };
  }
  try {
    const rx = new RegExp(q, 'i');
    return { test: (l) => rx.test(l) };
  } catch (e) {
    return { test: () => true, error: (e as Error).message };
  }
}
function visibleLines(): string[] {
  const filter = compileFilter();
  return state.log.join('').split(/\r?\n/).filter((l) => l.length && filter.test(l));
}
function renderLogLines(): void {
  const box = document.querySelector('#log-lines');
  if (!box) return;
  const lines = visibleLines();
  const filter = compileFilter();
  box.textContent = lines.join('\n') || t('logs.empty');
  const count = document.querySelector('#log-count');
  if (count) count.textContent = filter.error ? t('logs.badRegex', { why: filter.error }) : state.logFilter ? t('logs.matches', { n: lines.length }) : '';
  box.scrollTop = box.scrollHeight;
}
function renderLogs(): HTMLElement {
  const page = h(
    'section',
    { class: 'page page--wide', 'aria-labelledby': 'logs-title' },
    h('h1', { id: 'logs-title' }, t('logs.title')),
    h(
      'div',
      { class: 'searchbar' },
      h('input', {
        type: 'search',
        id: 'log-search',
        placeholder: t('logs.search'),
        'aria-label': t('logs.search'),
        value: state.logFilter,
        oninput: (e: Event) => { state.logFilter = (e.target as HTMLInputElement).value; renderLogLines(); },
      }),
      h('button', {
        type: 'button',
        class: prefs.logRegex ? 'chip chip--on' : 'chip',
        id: 'log-regex',
        'aria-pressed': prefs.logRegex ? 'true' : 'false',
        onclick: () => { prefs.logRegex = !prefs.logRegex; save('logRegex'); render(); },
      }, '.* ', t('logs.regex')),
      h('button', { type: 'button', class: 'chip', id: 'log-builder', 'aria-expanded': builderOpen ? 'true' : 'false', onclick: () => { builderOpen = !builderOpen; render(); } }, t('logs.builder')),
    ),
    h('p', { class: 'muted small', id: 'log-count', 'aria-live': 'polite' }),
    builderOpen ? renderRegexBuilder() : null,
    h(
      'div',
      { class: 'actions' },
      h('button', { type: 'button', class: 'tonal-btn', id: 'log-fetch', disabled: isPending('logs'), onclick: () => run('logs') }, t('logs.fetch')),
      h('button', { type: 'button', class: 'text-btn', id: 'log-export', 'aria-describedby': 'export-note', onclick: () => host.exportLog(visibleLines().join('\r\n')) }, t('logs.export')),
      h('button', { type: 'button', class: 'text-btn', onclick: () => { state.log = []; renderLogLines(); } }, t('logs.clear')),
    ),
    h('p', { class: 'muted small', id: 'export-note' }, t('logs.exportNote')),
    h('pre', { class: 'log', id: 'log-lines', tabindex: '0', 'aria-label': t('logs.title') }),
  );
  queueMicrotask(renderLogLines);
  return page;
}

const RX_PIECES: Array<[string, string, string]> = [
  ['^', 'start of line', '行頭'],
  ['$', 'end of line', '行尾'],
  ['\\d+', 'one or more digits', '一個或以上數字'],
  ['\\w+', 'a word', '一個字'],
  ['\\s+', 'spaces', '空格'],
  ['.*', 'anything', '任何嘢'],
  ['(error|fail)', 'error or fail', 'error 或者 fail'],
  ['[A-Z]{2,}', 'two or more capitals', '兩個或以上大階'],
];
function explainRegex(pattern: string): string[] {
  const out: string[] = [];
  for (const [piece, en, yue] of RX_PIECES) {
    if (pattern.includes(piece)) out.push(`${piece}  ${prefs.lang === 'yue' ? yue : prefs.lang === 'both' ? `${en} · ${yue}` : en}`);
  }
  return out;
}
function renderRegexBuilder(): HTMLElement {
  let pattern = prefs.logRegex ? state.logFilter : '';
  let sample = lastLine() || 'Step Docker: found, engine 27.3.1';
  let ignoreCase = true;
  const box = h('div', { class: 'rx', role: 'group', 'aria-label': t('rx.title') });
  const draw = () => {
    let result: string;
    try {
      const rx = new RegExp(pattern, ignoreCase ? 'i' : '');
      const m = sample.match(rx);
      result = m ? `✓ ${m[0]}` : '✗';
    } catch (e) {
      result = t('logs.badRegex', { why: (e as Error).message });
    }
    const patternInput = h('input', { type: 'text', id: 'rx-pattern', value: pattern, 'aria-label': t('rx.title'), oninput: (e: Event) => { pattern = (e.target as HTMLInputElement).value; drawKeep('#rx-pattern'); } });
    box.replaceChildren(
      h('h2', {}, t('rx.title')),
      h('div', { class: 'rx__pieces' }, ...RX_PIECES.map(([piece, en, yue]) =>
        h('button', { type: 'button', class: 'chip', title: prefs.lang === 'yue' ? yue : en, onclick: () => { pattern += piece; drawKeep('#rx-pattern'); } }, piece))),
      patternInput,
      h('label', { class: 'switch-row', for: 'rx-case' }, h('span', {}, t('rx.flags')), h('input', { type: 'checkbox', role: 'switch', class: 'switch', id: 'rx-case', checked: ignoreCase, onchange: (e: Event) => { ignoreCase = (e.target as HTMLInputElement).checked; drawKeep(); } })),
      h('label', { for: 'rx-sample' }, t('rx.test')),
      h('input', { type: 'text', id: 'rx-sample', value: sample, oninput: (e: Event) => { sample = (e.target as HTMLInputElement).value; drawKeep('#rx-sample'); } }),
      h('p', { class: 'rx__result', 'aria-live': 'polite' }, result),
      h('ul', { class: 'rx__explain' }, ...explainRegex(pattern).map((line) => h('li', {}, h('code', {}, line)))),
      h('button', { type: 'button', class: 'tonal-btn', onclick: () => { prefs.logRegex = true; state.logFilter = pattern; builderOpen = false; save('logRegex'); render(); } }, t('rx.use')),
    );
  };
  const drawKeep = (sel?: string) => {
    draw();
    if (sel) {
      const el = box.querySelector<HTMLInputElement>(sel);
      if (el) { el.focus(); el.setSelectionRange(el.value.length, el.value.length); }
    }
  };
  draw();
  return box;
}

// ---- Host settings (.env) ------------------------------------------------------------------
function renderHostSettings(): HTMLElement {
  const s = state.settings;
  const page = h('section', { class: 'page', 'aria-labelledby': 'set-title' },
    h('h1', { id: 'set-title' }, t('set.title')),
    h('p', { class: 'lead' }, t('set.lead')),
  );
  if (!s || !s.exists || !s.value) {
    page.append(h('p', { class: 'note', id: 'no-env' }, t('set.noEnv')), h('button', { type: 'button', class: 'filled-btn', onclick: () => activate('overview', '#start-btn') }, t('ov.start')));
    return page;
  }
  const v = { ...s.value };
  const fields: Array<[keyof HostSettings, string, string, string, Record<string, unknown>]> = [
    ['hostname', 'set.hostname', 'set.hostname.info', 'err.hostname', { type: 'text', autocomplete: 'off', spellcheck: 'false' }],
    ['httpPort', 'set.httpPort', 'set.httpPort.info', 'err.port', { type: 'number', min: 1024, max: 65535 }],
    ['sshPort', 'set.sshPort', 'set.sshPort.info', 'err.port', { type: 'number', min: 1024, max: 65535 }],
    ['memoryGb', 'set.memory', 'set.memory.info', 'err.memory', { type: 'number', min: 4, max: 256 }],
    ['cpus', 'set.cpus', 'set.cpus.info', 'err.cpus', { type: 'number', min: 1, max: 64 }],
  ];
  const form = h('form', {
    class: 'form',
    novalidate: true,
    onsubmit: async (e: Event) => {
      e.preventDefault();
      const result = await host.writeSettings(v);
      state.settingsErrors = result.errors || [];
      if (result.ok) {
        toast(t('set.saved'), 'ok');
        state.settings = await host.readSettings();
      } else toast(t('set.invalid'), 'error');
      render();
    },
  });
  for (const [key, label, info, err, attrs] of fields) {
    const id = `env-${key}`;
    const invalid = state.settingsErrors.includes(key) || (state.settingsErrors.includes('samePorts') && (key === 'httpPort' || key === 'sshPort'));
    const errText = state.settingsErrors.includes(key) ? t(err) : t('err.samePorts');
    form.append(
      h('div', { class: `field${invalid ? ' field--bad' : ''}`, 'data-search': `${t(label)} ${t(info)}` },
        h('div', { class: 'field__head' }, h('label', { for: id }, t(label)), ...infoButton(info, id)),
        h('input', {
          id,
          ...attrs,
          value: v[key],
          'aria-invalid': invalid ? 'true' : 'false',
          'aria-describedby': invalid ? `${id}-err` : `${id}-origin`,
          oninput: (e: Event) => {
            const raw = (e.target as HTMLInputElement).value;
            (v as Record<string, unknown>)[key] = key === 'hostname' ? raw.trim() : Number(raw);
          },
        }),
        invalid ? h('p', { class: 'field__err', id: `${id}-err` }, errText) : h('span', { class: 'origin', id: `${id}-origin` }, t('set.fromFile')),
      ),
    );
  }
  form.append(h('div', { class: 'actions' },
    h('button', { type: 'submit', class: 'filled-btn', id: 'env-save' }, t('set.save')),
    h('button', { type: 'button', class: 'text-btn', onclick: () => host.openWorkDir() }, t('set.openFolder')),
  ));
  page.append(form);
  page.append(renderFolderBlock());
  return page;
}

// ---- Preferences ---------------------------------------------------------------------------
let prefSearch = '';
function renderPreferences(): HTMLElement {
  const block = (search: string, ...children: Child[]) => h('div', { class: 'pref', 'data-search': search.toLowerCase() }, ...children);
  const funny = (key: 'funnyEn' | 'funnyYue', labelKey: string) =>
    block(`${t(labelKey)} ${t('pref.funny.info')}`,
      h('div', { class: 'field__head' }, h('label', { for: `pref-${key}` }, `${t(labelKey)}: ${prefs[key]}`), ...infoButton('pref.funny.info', `pref-${key}`)),
      h('input', { type: 'range', id: `pref-${key}`, min: 1, max: 5, step: 1, value: prefs[key], 'aria-valuetext': String(prefs[key]), oninput: (e: Event) => { prefs[key] = Number((e.target as HTMLInputElement).value); save(key); render(); document.getElementById(`pref-${key}`)?.focus(); } }),
      originNote(key));
  const blocks = [
    block(`${t('pref.lang')} ${t('pref.lang.info')}`,
      h('div', { class: 'field__head' }, h('span', { id: 'pref-lang-label' }, t('pref.lang')), ...infoButton('pref.lang.info', 'pref-lang')),
      segmented(t('pref.lang'), prefs.lang, [['en', 'English'], ['yue', '廣東話'], ['both', 'English · 廣東話']], (v) => { prefs.lang = v as Prefs['lang']; save('lang'); render(); }, 'pref-lang'),
      originNote('lang')),
    block(`${t('pref.mess')} ${t('mess.ask')}`,
      switchRow(t('pref.mess'), prefs.mess.on, (v) => { prefs.mess.on = v; if (v) prefs.mess.lastAt = Date.now(); save('mess.on'); render(); }, 'pref-mess'),
      h('div', { class: 'row' },
        h('label', { for: 'mess-from' }, t('pref.mess.quiet')),
        h('input', { type: 'number', id: 'mess-from', min: 0, max: 23, value: prefs.mess.quietFrom, onchange: (e: Event) => { prefs.mess.quietFrom = Math.min(23, Math.max(0, Number((e.target as HTMLInputElement).value) || 0)); save('mess.quietFrom'); } }),
        h('span', {}, '–'),
        h('input', { type: 'number', id: 'mess-to', min: 0, max: 23, value: prefs.mess.quietTo, 'aria-label': t('pref.mess.quiet'), onchange: (e: Event) => { prefs.mess.quietTo = Math.min(23, Math.max(0, Number((e.target as HTMLInputElement).value) || 0)); save('mess.quietTo'); } }))),
    block(`${t('pref.sound')} ${t('pref.sound.info')}`,
      h('div', { class: 'field__head' }, h('h2', {}, t('pref.sound')), ...infoButton('pref.sound.info', 'pref-sound')),
      switchRow(t('pref.sound'), prefs.sound.on, (v) => { prefs.sound.on = v; save('sound.on'); render(); if (v) playCue('ok'); }, 'pref-sound-on'),
      h('label', { for: 'pref-sound-volume' }, t('pref.sound.volume', { v: prefs.sound.volume })),
      h('input', { type: 'range', id: 'pref-sound-volume', min: 0, max: 100, step: 10, value: prefs.sound.volume, 'aria-valuetext': `${prefs.sound.volume}%`, onchange: (e: Event) => { prefs.sound.volume = Number((e.target as HTMLInputElement).value); save('sound.volume'); render(); playCue('ok'); document.getElementById('pref-sound-volume')?.focus(); } })),
    renderVocabularyBlock(),
    renderProblemLogBlock(),
    funny('funnyEn', 'pref.funnyEn'),
    funny('funnyYue', 'pref.funnyYue'),
    block(`${t('pref.name')} ${t('pref.name.info')}`,
      h('div', { class: 'field__head' }, h('label', { for: 'pref-name' }, t('pref.name')), ...infoButton('pref.name.info', 'pref-name')),
      h('input', { type: 'text', id: 'pref-name', maxlength: 60, value: prefs.displayName, placeholder: 'Material GitLab Host', onchange: (e: Event) => { prefs.displayName = (e.target as HTMLInputElement).value.trim(); save('displayName'); render(); } }),
      originNote('displayName')),
    block(`${t('pref.adhd')} ${t('pref.adhd.focus')} ${t('pref.adhd.lowStim')} ${t('pref.adhd.timer')} ${t('pref.adhd.next')}`,
      h('div', { class: 'field__head' }, h('h2', {}, t('pref.adhd')), ...infoButton('pref.adhd.info', 'pref-adhd')),
      ...(['focus', 'lowStim', 'timer', 'next'] as const).map((k) =>
        switchRow(t(`pref.adhd.${k}`), prefs.adhd[k], (v) => { prefs.adhd[k] = v; save(`adhd.${k}`); applyDocument(); render(); }, `adhd-${k}`)),
      originNote('adhd.focus')),
    block(`${t('pref.a11y')} ${t('pref.a11y.contrast')} ${t('pref.a11y.large')} ${t('pref.a11y.motion')} ${t('pref.a11y.ring')}`,
      h('div', { class: 'field__head' }, h('h2', {}, t('pref.a11y')), ...infoButton('pref.a11y.info', 'pref-a11y')),
      switchRow(t('pref.a11y.contrast'), prefs.a11y.contrast, (v) => { prefs.a11y.contrast = v; save('a11y.contrast'); applyDocument(); }, 'a11y-contrast'),
      switchRow(t('pref.a11y.large'), prefs.a11y.largeTargets, (v) => { prefs.a11y.largeTargets = v; save('a11y.largeTargets'); applyDocument(); }, 'a11y-large'),
      switchRow(t('pref.a11y.motion'), prefs.a11y.reduceMotion, (v) => { prefs.a11y.reduceMotion = v; save('a11y.reduceMotion'); applyDocument(); }, 'a11y-motion'),
      switchRow(t('pref.a11y.ring'), prefs.a11y.focusRing, (v) => { prefs.a11y.focusRing = v; save('a11y.focusRing'); applyDocument(); }, 'a11y-ring')),
    block(`${t('pref.export')} ${t('pref.import')} export import json`,
      h('div', { class: 'actions' },
        h('button', { type: 'button', class: 'tonal-btn', id: 'pref-export', 'aria-describedby': 'pref-export-note', onclick: () => download('material-gitlab-host-preferences.json', JSON.stringify(prefs, null, 2)) }, t('pref.export')),
        h('label', { class: 'text-btn file-btn' }, t('pref.import'), h('input', { type: 'file', accept: 'application/json', class: 'visually-hidden', onchange: importPrefs })),
        h('button', { type: 'button', class: 'text-btn', 'aria-describedby': 'up-status', onclick: async () => { const s = await host.checkUpdate(); state.update = s; renderBanner(); if (s.state === 'current') toast(t('up.current'), 'ok'); else if (s.state === 'unavailable') toast(t('up.unavailable', { why: s.detail || '?' })); } }, t('up.check')),
      ),
      h('p', { class: 'muted small', id: 'pref-export-note' }, t('pref.exportNote')),
      h('p', { class: 'muted small', id: 'up-status' }, `v${state.info?.version || '?'}`)),
  ];
  const needle = prefSearch.trim().toLowerCase();
  const shown = blocks.filter((b) => !needle || (b.dataset.search || '').includes(needle));
  return h('section', { class: 'page', 'aria-labelledby': 'pref-title' },
    h('h1', { id: 'pref-title' }, t('pref.title')),
    h('input', { type: 'search', id: 'pref-search', placeholder: t('pref.search'), 'aria-label': t('pref.search'), value: prefSearch, oninput: (e: Event) => { prefSearch = (e.target as HTMLInputElement).value; render(); const el = $('#pref-search') as HTMLInputElement; el.focus(); el.setSelectionRange(el.value.length, el.value.length); } }),
    ...(shown.length ? shown : [h('p', { class: 'muted' }, t('pref.none'))]),
  );
}
function download(name: string, text: string): void {
  const url = URL.createObjectURL(new Blob([text], { type: 'application/json;charset=utf-8' }));
  const a = h('a', { href: url, download: name });
  a.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
async function importPrefs(e: Event): Promise<void> {
  const file = (e.target as HTMLInputElement).files?.[0];
  if (!file) return;
  try {
    const parsed = JSON.parse(await file.text());
    localStorage.setItem(STORE, JSON.stringify({ ...prefs, ...parsed }));
    Object.assign(prefs, loadPrefs());
    save();
    applyDocument();
    render();
    toast(t('set.saved'), 'ok');
  } catch (err) {
    toast(t('logs.badRegex', { why: (err as Error).message }), 'error');
  }
}

// ---- Appearance ----------------------------------------------------------------------------
function hexToRgb(hex: string): [number, number, number] {
  const n = Number.parseInt(hex.slice(1), 16);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
}
function rgbToHsl([r, g, b]: [number, number, number]): [number, number, number] {
  r /= 255; g /= 255; b /= 255;
  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  const l = (max + min) / 2;
  if (max === min) return [0, 0, Math.round(l * 100)];
  const d = max - min;
  const s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
  let hue = max === r ? (g - b) / d + (g < b ? 6 : 0) : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
  hue *= 60;
  return [Math.round(hue), Math.round(s * 100), Math.round(l * 100)];
}
function snapshotAppearance(): void {
  state.appearanceUndo.push({ theme: prefs.theme, density: prefs.density, seed: prefs.seed, fontScale: prefs.fontScale });
  if (state.appearanceUndo.length > 30) state.appearanceUndo.shift();
}
function renderAppearance(): HTMLElement {
  const rgb = hexToRgb(prefs.seed);
  const hsl = rgbToHsl(rgb);
  const set = (fn: () => void, key: string) => { snapshotAppearance(); fn(); save(key); applyDocument(); render(); };
  return h('section', { class: 'page', 'aria-labelledby': 'ap-title' },
    h('h1', { id: 'ap-title' }, t('ap.title')),
    h('div', { class: 'pref' },
      switchRow(t('ap.classic'), prefs.classic, (v) => set(() => { prefs.classic = v; }, 'classic'), 'ap-classic'),
      h('p', { class: 'muted small' }, t('ap.classic.info')),
      originNote('classic')),
    h('div', { class: 'pref' },
      h('div', { class: 'field__head' }, h('span', {}, t('ap.theme')), ...infoButton('ap.theme.info', 'ap-theme')),
      segmented(t('ap.theme'), prefs.theme, [['system', t('ap.system')], ['light', t('ap.light')], ['dark', t('ap.dark')]], (v) => set(() => { prefs.theme = v as Prefs['theme']; }, 'theme'), 'ap-theme'),
      originNote('theme')),
    h('div', { class: 'pref' },
      h('div', { class: 'field__head' }, h('span', {}, t('ap.density')), ...infoButton('ap.density.info', 'ap-density')),
      segmented(t('ap.density'), prefs.density, [['comfortable', t('ap.comfortable')], ['compact', t('ap.compact')]], (v) => set(() => { prefs.density = v as Prefs['density']; }, 'density'), 'ap-density'),
      originNote('density')),
    h('div', { class: 'pref' },
      h('div', { class: 'field__head' }, h('label', { for: 'ap-seed' }, t('ap.seed')), ...infoButton('ap.seed.info', 'ap-seed')),
      h('div', { class: 'row' },
        h('input', { type: 'color', id: 'ap-seed', value: prefs.seed, onchange: (e: Event) => set(() => { prefs.seed = (e.target as HTMLInputElement).value; }, 'seed') }),
        h('dl', { class: 'color-formats' },
          h('dt', {}, 'HEX'), h('dd', {}, h('input', { type: 'text', 'aria-label': 'HEX', value: prefs.seed.toUpperCase(), pattern: '#[0-9A-Fa-f]{6}', onchange: (e: Event) => { const v = (e.target as HTMLInputElement).value.trim(); if (/^#[0-9a-f]{6}$/i.test(v)) set(() => { prefs.seed = v.toLowerCase(); }, 'seed'); } })),
          h('dt', {}, 'RGB'), h('dd', {}, h('code', {}, `rgb(${rgb.join(', ')})`)),
          h('dt', {}, 'HSL'), h('dd', {}, h('code', {}, `hsl(${hsl[0]}, ${hsl[1]}%, ${hsl[2]}%)`)),
        )),
      originNote('seed')),
    h('div', { class: 'pref' },
      h('div', { class: 'field__head' }, h('label', { for: 'ap-font' }, `${t('ap.font')}: ${prefs.fontScale}%`), ...infoButton('ap.font.info', 'ap-font')),
      h('input', { type: 'range', id: 'ap-font', min: 85, max: 140, step: 5, value: prefs.fontScale, onchange: (e: Event) => set(() => { prefs.fontScale = Number((e.target as HTMLInputElement).value); }, 'fontScale') }),
      h('p', { class: 'preview' }, t('ap.preview')),
      originNote('fontScale')),
    h('div', { class: 'actions' },
      h('button', { type: 'button', class: 'text-btn', disabled: state.appearanceUndo.length === 0, onclick: () => { const last = state.appearanceUndo.pop(); if (last) { Object.assign(prefs, last); save(); applyDocument(); render(); } } }, t('ap.undo')),
      h('button', { type: 'button', class: 'text-btn', onclick: () => set(() => { prefs.theme = DEFAULTS.theme; prefs.density = DEFAULTS.density; prefs.seed = DEFAULTS.seed; prefs.fontScale = DEFAULTS.fontScale; ['theme', 'density', 'seed', 'fontScale'].forEach((k) => userSet.delete(k)); }, '') }, t('ap.reset')),
      h('button', { type: 'button', class: 'tonal-btn', onclick: () => download('material-gitlab-host-appearance.json', JSON.stringify({ theme: prefs.theme, density: prefs.density, seed: prefs.seed, fontScale: prefs.fontScale }, null, 2)) }, t('ap.preset')),
    ),
  );
}

// ---- Changelog -----------------------------------------------------------------------------
const CHANGELOG: Array<{ version: string; date: string; commit: string; en: string; yue: string }> = [
  {
    version: '0.2.0',
    date: '2026-11-12',
    commit: 'main',
    en: 'One-click host: starts Material GitLab in Docker, health and status, host settings, live logs with regex search, setup wizard, unsigned Squirrel updates.',
    yue: '一鍵主機：用 Docker 開 Material GitLab、狀態檢查、主機設定、即時記錄同正則搜尋、設定精靈、冇簽署 Squirrel 更新。',
  },
  {
    version: '0.1.0',
    date: '2026-10-01',
    commit: 'main',
    en: 'Preview shell that only described a deployment plan.',
    yue: '淨係講部署計劃嘅預覽版。',
  },
];
let changelogSearch = '';
let changelogFrom = '';
function renderChangelog(): HTMLElement {
  const needle = changelogSearch.trim().toLowerCase();
  const rows = CHANGELOG.filter((e) => (!changelogFrom || e.date >= changelogFrom) && (!needle || `${e.version} ${e.en} ${e.yue}`.toLowerCase().includes(needle)));
  return h('section', { class: 'page', 'aria-labelledby': 'ch-title' },
    h('h1', { id: 'ch-title' }, t('ch.title')),
    h('div', { class: 'searchbar' },
      h('input', { type: 'search', id: 'ch-search', placeholder: t('ch.search'), 'aria-label': t('ch.search'), value: changelogSearch, oninput: (e: Event) => { changelogSearch = (e.target as HTMLInputElement).value; render(); const el = $('#ch-search') as HTMLInputElement; el.focus(); el.setSelectionRange(el.value.length, el.value.length); } }),
      h('label', { for: 'ch-from', class: 'muted small' }, t('ch.from')),
      h('input', { type: 'date', id: 'ch-from', value: changelogFrom, onchange: (e: Event) => { changelogFrom = (e.target as HTMLInputElement).value; render(); } }),
    ),
    rows.length
      ? h('ol', { class: 'changelog' }, ...rows.map((e) => h('li', {},
          h('h2', {}, `v${e.version}`, h('span', { class: 'muted small' }, ` ${e.date}`)),
          prefs.lang !== 'yue' ? h('p', {}, e.en) : null,
          prefs.lang !== 'en' ? h('p', { lang: 'yue' }, e.yue) : null,
          h('button', { type: 'button', class: 'text-btn', onclick: () => host.openExternal(`https://github.com/Ding-Ding-Projects/material-gitlab/commits/${e.commit}/tools/material-gitlab-deployer`) }, t('ch.commit')))))
      : h('p', { class: 'muted' }, t('ch.none')),
  );
}

// ---- Update banner -------------------------------------------------------------------------
function renderBanner(): void {
  const banner = $('#update-banner');
  const u = state.update;
  if (u.state !== 'ready' || prefs.bannerDismissed === u.version) {
    banner.hidden = true;
    return;
  }
  banner.hidden = false;
  banner.replaceChildren(
    h('span', {}, t('up.ready', { v: u.version || '' })),
    h('button', { type: 'button', class: 'filled-btn', onclick: () => host.restartToUpdate() }, t('up.restart')),
    h('button', { type: 'button', class: 'text-btn', onclick: () => { prefs.bannerDismissed = u.version || ''; save(); renderBanner(); } }, t('up.later')),
  );
}

// ---- "Did you clean the mess yet?" (at most once every 3 hours, never blocking) -------------
const MESS_EVERY = 3 * 60 * 60 * 1000;
function inQuietHours(hour: number, from: number, to: number): boolean {
  return from === to ? false : from < to ? hour >= from && hour < to : hour >= from || hour < to;
}
function messDue(now: number): boolean {
  const m = prefs.mess;
  return m.on && now - m.lastAt >= MESS_EVERY && !inQuietHours(new Date(now).getHours(), m.quietFrom, m.quietTo);
}
function renderMess(show: boolean): void {
  const note = document.getElementById('mess-note');
  if (!note) return;
  note.hidden = !show;
  if (!show) return;
  note.replaceChildren(
    h('span', { class: 'mess__text' }, h('strong', {}, t('mess.ask')), ' ', t('mess.atom')),
    h('button', { type: 'button', class: 'tonal-btn', onclick: () => renderMess(false) }, t('mess.done')),
    h('button', { type: 'button', class: 'text-btn', onclick: () => { prefs.mess.lastAt = Date.now() - MESS_EVERY + 60 * 60 * 1000; save('mess.lastAt'); renderMess(false); } }, t('mess.later')),
    h('button', { type: 'button', class: 'text-btn', onclick: () => { prefs.mess.on = false; save('mess.on'); renderMess(false); } }, t('mess.off')),
  );
}
function checkMess(): void {
  // Re-read storage so a second window or a restart never doubles the reminder.
  prefs.mess = { ...prefs.mess, ...(loadPrefs().mess) };
  const now = Date.now();
  if (!messDue(now)) return;
  prefs.mess.lastAt = now;
  save('mess.lastAt');
  renderMess(true);
}

// ---- Action sounds ---------------------------------------------------------------------------
// Short cues made in code with Web Audio (no sound files, nothing downloaded). One table maps each
// meaningful outcome to its cue. Playback never blocks or changes the outcome, and the visible
// toast or note always says the same thing.
type Cue = 'ok' | 'fail' | 'tada' | 'invalid' | 'queued';
const CUES: Record<Cue, Array<[number, number, number]>> = {
  // [frequency Hz, start s, length s]
  ok: [[660, 0, 0.12], [880, 0.1, 0.18]],
  fail: [[392, 0, 0.18], [294, 0.16, 0.26]],
  tada: [[523, 0, 0.12], [659, 0.1, 0.12], [784, 0.2, 0.12], [1047, 0.3, 0.4]],
  invalid: [[220, 0, 0.12], [220, 0.16, 0.12]],
  queued: [[740, 0, 0.08]],
};
let audio: AudioContext | null = null;
function soundAllowed(now = Date.now()): boolean {
  return prefs.sound.on && prefs.sound.volume > 0 && !inQuietHours(new Date(now).getHours(), prefs.mess.quietFrom, prefs.mess.quietTo);
}
function playCue(cue: Cue): void {
  if (!soundAllowed()) return;
  try {
    audio ??= new AudioContext();
    const t0 = audio.currentTime + 0.01;
    const peak = (prefs.sound.volume / 100) * 0.25;
    for (const [freq, start, len] of CUES[cue]) {
      const osc = audio.createOscillator();
      const gain = audio.createGain();
      osc.type = cue === 'fail' || cue === 'invalid' ? 'triangle' : 'sine';
      osc.frequency.value = freq;
      gain.gain.setValueAtTime(0.0001, t0 + start);
      gain.gain.exponentialRampToValueAtTime(peak, t0 + start + 0.015);
      gain.gain.exponentialRampToValueAtTime(0.0001, t0 + start + len);
      osc.connect(gain).connect(audio.destination);
      osc.start(t0 + start);
      osc.stop(t0 + start + len + 0.02);
    }
  } catch {
    /* No audio device: the visible feedback is already complete. */
  }
}

// ---- Personal vocabulary: settings, drop anywhere, celebration ------------------------------
let vocabCount = 0;
let vocabError = '';
function setVocabulary(r: VocabResult | null): void {
  vocabRules = r && r.ok ? compileVocabulary(r.vocabulary.entries) : [];
  vocabCount = vocabRules.length;
}
function celebrate(headline: string): void {
  document.getElementById('vocab-party')?.remove();
  const party = h('div', { class: 'vocab-party', id: 'vocab-party', 'aria-hidden': 'true' }, h('span', { class: 'vocab-party__headline' }, headline));
  document.body.append(party);
  const live = document.getElementById('vocab-live');
  if (live) live.textContent = headline;
  setTimeout(() => party.classList.add('vocab-party--out'), 3400);
  setTimeout(() => party.remove(), 4000);
}
async function applyVocabularyText(text: string): Promise<void> {
  const r = await host.applyVocabulary(text);
  if (!r.ok) { vocabError = r.error; playCue('invalid'); render(); return; }
  vocabError = '';
  setVocabulary(r);
  render();
  playCue('tada');
  celebrate(r.headline);
}
let plog: ProblemState | null = null;
let plogForm = { owner: '', name: '' };
let plogNote = '';
async function refreshProblems(): Promise<void> { try { plog = await host.problems(); } catch { plog = null; } render(); }
function renderProblemLogBlock(): HTMLElement {
  const p = plog;
  const on = Boolean(p?.enabled);
  const setNote = (r: { ok: boolean; error?: string; state?: ProblemState }) => { plogNote = r.ok ? '' : t('plog.err', { why: r.error ?? '?' }); if (r.state) plog = r.state; render(); };
  return h('div', { class: 'pref', 'data-search': `${t('plog.title')} ${t('plog.info')} github gh private`.toLowerCase() },
    h('div', { class: 'field__head' }, h('h2', {}, t('plog.title')), ...infoButton('plog.info', 'pref-plog')),
    h('p', { class: 'muted' }, t('plog.count', { n: p?.count ?? 0 }), p?.lastSentAt ? ` · ${t('plog.sent', { when: new Date(p.lastSentAt).toLocaleString() })}` : ''),
    p?.lastError ? h('p', { class: 'note note--bad', role: 'status' }, t('plog.err', { why: p.lastError })) : null,
    plogNote ? h('p', { class: 'note note--bad', role: 'alert' }, plogNote) : null,
    h('div', { class: 'row' },
      p?.ghReady ? h('span', { class: 'chip chip--ok' }, t('plog.ready')) : h('button', { type: 'button', class: 'tonal-btn', onclick: async () => { await host.problemsSignIn(); } }, t('plog.signin')),
      h('button', { type: 'button', class: 'text-btn', onclick: () => void refreshProblems() }, '↻')),
    h('div', { class: 'row' },
      h('label', { for: 'plog-owner', class: 'visually-hidden' }, t('plog.owner')),
      h('input', { type: 'text', id: 'plog-owner', placeholder: t('plog.owner'), value: p?.repo?.owner ?? plogForm.owner, oninput: (e: Event) => { plogForm.owner = (e.target as HTMLInputElement).value; } }),
      h('label', { for: 'plog-name', class: 'visually-hidden' }, t('plog.repo')),
      h('input', { type: 'text', id: 'plog-name', placeholder: t('plog.repo'), value: p?.repo?.name ?? plogForm.name, oninput: (e: Event) => { plogForm.name = (e.target as HTMLInputElement).value; } }),
      h('button', { type: 'button', class: 'tonal-btn', onclick: async () => setNote(await host.setProblems({ owner: plogForm.owner || p?.repo?.owner || '', name: plogForm.name || p?.repo?.name || '' })) }, t('plog.check'))),
    switchRow(t('plog.auto'), on, async (v) => setNote(await host.setProblems({ enabled: v })), 'plog-auto'),
    p?.preview ? h('details', { class: 'plog-preview' }, h('summary', {}, t('plog.preview')),
      h('ul', {}, ...p.preview.entries.map((e) => h('li', {}, `${e.category} · ${e.code} × ${e.count} (${e.versions.join(', ')})`)))) : null,
    h('div', { class: 'row' },
      h('button', { type: 'button', class: 'filled-btn', disabled: !on || !p?.count, onclick: async () => setNote(await host.sendProblems()) }, t('plog.send')),
      p?.count ? h('button', { type: 'button', class: 'text-btn', onclick: async () => { plog = await host.clearProblems(); render(); } }, t('plog.clear')) : null));
}
function renderVocabularyBlock(): HTMLElement {
  return h('div', { class: 'pref', 'data-search': `${t('vocab.title')} ${t('vocab.info')} json`.toLowerCase() },
    h('div', { class: 'field__head' }, h('h2', {}, t('vocab.title')), ...infoButton('vocab.info', 'pref-vocab')),
    h('p', { class: 'muted', id: 'vocab-status' }, vocabCount ? t('vocab.loaded', { n: vocabCount }) : t('vocab.none')),
    vocabError ? h('p', { class: 'note note--bad', role: 'alert' }, t('vocab.bad', { why: vocabError })) : null,
    h('div', { class: 'row' },
      h('label', { class: 'tonal-btn', for: 'vocab-file' }, t('vocab.pick')),
      h('input', { type: 'file', id: 'vocab-file', accept: '.json,application/json', class: 'visually-hidden', onchange: async (e: Event) => { const f = (e.target as HTMLInputElement).files?.[0]; if (f) await applyVocabularyText(await f.text()); } }),
      vocabCount ? h('button', { type: 'button', class: 'text-btn', onclick: async () => { await host.clearVocabulary(); setVocabulary(null); render(); } }, t('vocab.clear')) : null));
}
document.addEventListener('dragover', (e) => { if (e.dataTransfer?.types.includes('Files')) e.preventDefault(); });
document.addEventListener('drop', (e) => {
  const file = e.dataTransfer?.files?.[0];
  if (!file) return;
  e.preventDefault();
  if (!/\.json$/i.test(file.name) && file.type !== 'application/json') { vocabError = 'Only a .json file can be dropped here.'; playCue('invalid'); render(); return; }
  void file.text().then(applyVocabularyText);
});

// ---- Command palette -----------------------------------------------------------------------
type Command = { label: string; run: () => void; hint?: string };
function commands(): Command[] {
  const list: Command[] = [];
  for (const tab of TABS) list.push({ label: tabLabel(tab.id), hint: '⇥', run: () => activate(tab.id) });
  list.push(
    { label: t('ov.start'), run: () => activate('overview', '#start-btn') },
    { label: t('ov.stop'), run: () => activate('overview', '#stop-btn') },
    { label: t('ov.open'), run: () => activate('overview', '#open-btn') },
    { label: t('ov.check'), run: () => activate('overview', '#health-btn') },
    { label: t('logs.fetch'), run: () => activate('logs', '#log-fetch') },
    { label: t('logs.export'), run: () => activate('logs', '#log-export') },
    { label: t('logs.builder'), run: () => { builderOpen = true; activate('logs', '#rx-pattern'); } },
    { label: t('strip.openEvery'), run: () => { prefs.tabs.closed = []; save(); render(); } },
    { label: t('up.check'), run: () => void host.checkUpdate() },
  );
  const settingCmds: Array<[string, string, string]> = [
    ['set.hostname', 'settings:host', '#env-hostname'],
    ['set.httpPort', 'settings:host', '#env-httpPort'],
    ['set.sshPort', 'settings:host', '#env-sshPort'],
    ['set.memory', 'settings:host', '#env-memoryGb'],
    ['set.cpus', 'settings:host', '#env-cpus'],
    ['pref.lang', 'preferences', '#pref-lang [aria-checked="true"]'],
    ['pref.funnyEn', 'preferences', '#pref-funnyEn'],
    ['pref.funnyYue', 'preferences', '#pref-funnyYue'],
    ['pref.name', 'preferences', '#pref-name'],
    ['pref.adhd.focus', 'preferences', '#adhd-focus'],
    ['pref.adhd.lowStim', 'preferences', '#adhd-lowStim'],
    ['pref.adhd.timer', 'preferences', '#adhd-timer'],
    ['pref.adhd.next', 'preferences', '#adhd-next'],
    ['pref.a11y.contrast', 'preferences', '#a11y-contrast'],
    ['pref.a11y.large', 'preferences', '#a11y-large'],
    ['pref.a11y.motion', 'preferences', '#a11y-motion'],
    ['pref.a11y.ring', 'preferences', '#a11y-ring'],
    ['ap.classic', 'appearance', '#ap-classic'],
    ['ap.theme', 'appearance', '#ap-theme [aria-checked="true"]'],
    ['ap.density', 'appearance', '#ap-density [aria-checked="true"]'],
    ['ap.seed', 'appearance', '#ap-seed'],
    ['ap.font', 'appearance', '#ap-font'],
  ];
  for (const [key, tab, sel] of settingCmds) {
    list.push({ label: `${t(key)}  ·  ${tabLabel(tab.split(':')[0])}`, run: () => { prefSearch = ''; activate(tab, sel); } });
  }
  // Live controls in results: the language and theme can be flipped right here.
  for (const [lang, label] of [['en', 'English'], ['yue', '廣東話'], ['both', 'English · 廣東話']] as const) {
    list.push({ label: `${t('pref.lang')}: ${label}`, hint: prefs.lang === lang ? '●' : '', run: () => { prefs.lang = lang; save('lang'); render(); } });
  }
  list.push({ label: `${t('ap.classic')}: ${prefs.classic ? '●' : '○'}`, run: () => { prefs.classic = !prefs.classic; save('classic'); applyDocument(); render(); } });
  for (const theme of ['system', 'light', 'dark'] as const) {
    list.push({ label: `${t('ap.theme')}: ${t(`ap.${theme}`)}`, hint: prefs.theme === theme ? '●' : '', run: () => { prefs.theme = theme; save('theme'); applyDocument(); render(); } });
  }
  return list;
}
let paletteReturn: HTMLElement | null = null;
function openPalette(): void {
  const box = $('#palette');
  paletteReturn = document.activeElement as HTMLElement;
  box.hidden = false;
  let query = '';
  let index = 0;
  const input = h('input', { type: 'text', role: 'combobox', 'aria-expanded': 'true', 'aria-controls': 'palette-list', 'aria-autocomplete': 'list', placeholder: t('pal.placeholder'), 'aria-label': t('pal.label') });
  const list = h('ul', { role: 'listbox', id: 'palette-list', 'aria-label': t('pal.label') });
  const matches = () => commands().filter((c) => c.label.toLowerCase().includes(query.toLowerCase()));
  const draw = () => {
    const items = matches();
    index = Math.min(index, Math.max(items.length - 1, 0));
    list.replaceChildren(...(items.length ? items.map((c, i) => h('li', {
      role: 'option',
      id: `pal-${i}`,
      'aria-selected': i === index ? 'true' : 'false',
      class: i === index ? 'on' : '',
      onmousedown: (e: Event) => { e.preventDefault(); closePalette(false); c.run(); },
    }, h('span', {}, c.label), c.hint ? h('span', { class: 'muted' }, c.hint) : null)) : [h('li', { class: 'muted' }, t('pal.none'))]));
    input.setAttribute('aria-activedescendant', items.length ? `pal-${index}` : '');
    list.querySelector('.on')?.scrollIntoView({ block: 'nearest' });
  };
  input.addEventListener('input', () => { query = input.value; index = 0; draw(); });
  input.addEventListener('keydown', (e) => {
    const items = matches();
    if (e.key === 'ArrowDown') { e.preventDefault(); index = (index + 1) % Math.max(items.length, 1); draw(); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); index = (index - 1 + items.length) % Math.max(items.length, 1); draw(); }
    else if (e.key === 'Enter' && items[index]) { e.preventDefault(); closePalette(false); items[index].run(); }
    else if (e.key === 'Escape') { e.preventDefault(); closePalette(true); }
    else if (e.key === 'Tab') e.preventDefault();
  });
  const dialog = h('div', { class: 'palette__card', role: 'dialog', 'aria-modal': 'true', 'aria-label': t('pal.label') }, input, list);
  box.replaceChildren(h('div', { class: 'palette__scrim', onclick: () => closePalette(true) }), dialog);
  draw();
  input.focus();
}
function closePalette(restore: boolean): void {
  const box = $('#palette');
  box.hidden = true;
  box.replaceChildren();
  if (restore) paletteReturn?.focus();
}

// ---- Dim sum surprise ----------------------------------------------------------------------
type Dish = { id: string; en: string; zh: string; file: string; altEn: string; altYue: string };
async function maybeDimSum(): Promise<void> {
  if (Math.random() >= 0.1) return;
  let dishes: Dish[] = [];
  try {
    dishes = await (await fetch('dimsum.json')).json();
  } catch {
    return;
  }
  const dish = dishes[Math.floor(Math.random() * dishes.length)];
  if (!dish) return;
  dimSumDish = dish;
  renderStrip();
}

// The card sits in the tab strip's own flow, so it never covers the page or steals focus.
let dimSumDish: Dish | null = null;
function renderDimSum(): HTMLElement | null {
  const dish = dimSumDish;
  if (!dish) return null;
  const img = h('img', {
    src: `https://github.com/Ding-Ding-Projects/dim-sum-photos/releases/download/catalog-v1/${dish.file}`,
    alt: prefs.lang === 'yue' ? dish.altYue : dish.altEn,
    width: 64,
    height: 64,
    referrerpolicy: 'no-referrer',
  });
  const fallback = () => {
    if (img.isConnected && !img.complete) img.dispatchEvent(new Event('error'));
  };
  img.addEventListener('error', () => img.replaceWith(h('div', { class: 'dimsum__ph', role: 'img', 'aria-label': t('dim.noImage') }, h('span', {}, t('dim.noImage')))), { once: true });
  // An offline PC never fires error for a stalled request; give up after eight seconds.
  setTimeout(fallback, 8000);
  return h('aside', { class: 'dimsum', id: 'dimsum', 'aria-label': t('dim.title') },
    img,
    h('div', { class: 'dimsum__text' }, h('strong', {}, t('dim.title')), h('p', {}, dish.en), h('p', { lang: 'zh-HK' }, dish.zh)),
    h('button', { type: 'button', class: 'icon-btn', 'aria-label': t('dim.close'), onclick: () => { dimSumDish = null; renderStrip(); } }, '×'),
  );
}

// ---- Document-level settings ---------------------------------------------------------------
function applyDocument(): void {
  const root = document.documentElement;
  const dark = prefs.theme === 'dark' || (prefs.theme === 'system' && matchMedia('(prefers-color-scheme: dark)').matches);
  root.dataset.theme = dark ? 'dark' : 'light';
  root.dataset.density = prefs.density;
  root.dataset.focus = String(prefs.adhd.focus);
  root.dataset.lowStim = String(prefs.adhd.lowStim);
  root.dataset.contrast = String(prefs.a11y.contrast);
  root.dataset.large = String(prefs.a11y.largeTargets);
  root.dataset.motion = prefs.a11y.reduceMotion || prefs.adhd.lowStim ? 'reduce' : 'full';
  root.dataset.ring = String(prefs.a11y.focusRing);
  root.lang = prefs.lang === 'yue' ? 'zh-HK' : 'en';
  root.style.setProperty('--seed', prefs.seed);
  root.dataset.look = prefs.classic ? 'classic' : 'material';
  const look = document.getElementById('look-css') as HTMLLinkElement | null;
  const sheet = prefs.classic ? 'classic.css' : 'styles.css';
  if (look && look.getAttribute('href') !== sheet) look.setAttribute('href', sheet);
  root.style.fontSize = `${prefs.fontScale}%`;
  const name = prefs.displayName || 'Material GitLab Host';
  $('#display-name').textContent = applyWording(name);
  document.title = applyWording(name);
  const timer = $('#timer');
  timer.hidden = !prefs.adhd.timer;
}

function renderSettingsArea(): HTMLElement {
  const pages: Array<[SettingsPage, string, () => HTMLElement]> = [
    ['host', 'set.title', renderHostSettings],
    ['preferences', 'pref.title', renderPreferences],
    ['appearance', 'ap.title', renderAppearance],
  ];
  const current = pages.find(([id]) => id === settingsPage) ?? pages[0];
  const page = current[2]();
  const pills = h('div', { class: 'pills', role: 'tablist', 'aria-label': t('set.groups') },
    ...pages.map(([id, key]) => h('button', {
      type: 'button',
      role: 'tab',
      class: `pill${id === current[0] ? ' pill--on' : ''}`,
      'aria-selected': String(id === current[0]),
      onclick: () => activate(`settings:${id}`),
    }, t(key))));
  page.prepend(pills);
  return page;
}

// ---- Tools: local Base64 toolkit (logic in base64.js) ---------------------------------------
type B64 = {
  encode(b: Uint8Array, o?: { variant?: string; pad?: boolean; lineLength?: number }): string;
  decode(t: string, o?: { variant?: string; strict?: boolean }): { ok: true; bytes: Uint8Array } | { ok: false; offset: number; error: string };
  textToBytes(t: string, enc: string): Uint8Array; bytesToText(b: Uint8Array, enc: string): string;
  buildDataUrl(mime: string, b: Uint8Array): string; parseDataUrl(u: string): { ok: true; mime: string; bytes: Uint8Array } | { ok: false; error: string; offset?: number };
  sniff(b: Uint8Array): string; sha256(b: Uint8Array): Promise<string>;
};
const B64 = (window as unknown as { MaterialBase64?: B64 }).MaterialBase64;
let toolPage: 'base64' | 'draw' | 'api' = 'base64';
type ApiStore = { collection: { name: string; variables: ApiKV[]; folders: Array<{ id: string; name: string; items: ApiReq[] }>; items: ApiReq[] }; envs: Array<{ name: string; vars: ApiKV[] }>; env: number; globals: ApiKV[]; current: string };
const API_KEY = 'material-gitlab-host.api.v1';
const apiBlank = (): ApiReq => ({ id: `r${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`, name: 'New request', method: 'GET', url: '{{host}}/api/v4/version', headers: [], query: [], auth: { type: 'none' }, body: { mode: 'none' } });
let api: ApiStore = (() => { try { const v = JSON.parse(localStorage.getItem(API_KEY) || 'null'); if (v && v.collection) return v; } catch { /* fresh */ } const r = apiBlank(); return { collection: { name: 'My requests', variables: [], folders: [], items: [r] }, envs: [{ name: 'Local', vars: [{ key: 'host', value: 'http://localhost:8929' }] }], env: 0, globals: [], current: r.id }; })();
let apiResult: ApiResult | null = null;
let apiBusy = false;
let apiNote = '';
const apiSave = () => { try { localStorage.setItem(API_KEY, JSON.stringify(api)); } catch { /* storage full */ } };
const apiAll = () => [...api.collection.items, ...api.collection.folders.flatMap((f) => f.items)];
const apiCur = () => apiAll().find((r) => r.id === api.current) ?? api.collection.items[0] ?? apiAll()[0];
const kvText = (list: ApiKV[], sep: string) => list.map((x) => `${x.enabled === false ? '# ' : ''}${x.key}${sep}${x.value}`).join('\n');
const kvParse = (text: string, sep: string): ApiKV[] => text.split('\n').map((l) => l.trim()).filter(Boolean).map((l) => { const off = l.startsWith('#'); const body = off ? l.replace(/^#\s*/, '') : l; const i = body.indexOf(sep); return { key: (i < 0 ? body : body.slice(0, i)).trim(), value: i < 0 ? '' : body.slice(i + sep.length).trim(), enabled: !off }; });
const b64 = { mode: 'text' as 'text' | 'file' | 'data', dir: 'encode' as 'encode' | 'decode', variant: 'standard', pad: true, strict: true, encoding: 'utf-8', input: '', note: '', job: null as null | { name: string; done: number; total: number; paused: boolean; cancelled: boolean }, result: null as null | { url: string; name: string; info: string; verified: string; preview: string } };
function b64Output(): { text: string; error: string } {
  if (!B64 || !b64.input) return { text: '', error: '' };
  try {
    if (b64.mode === 'data') {
      if (b64.dir === 'encode') return { text: B64.buildDataUrl('text/plain;charset=utf-8', B64.textToBytes(b64.input, 'utf-8')), error: '' };
      const r = B64.parseDataUrl(b64.input);
      return r.ok ? { text: `${r.mime}\n\n${B64.bytesToText(r.bytes, 'utf-8')}`, error: '' } : { text: '', error: r.error };
    }
    if (b64.dir === 'encode') return { text: B64.encode(B64.textToBytes(b64.input, b64.encoding), { variant: b64.variant, pad: b64.pad }), error: '' };
    const r = B64.decode(b64.input, { variant: b64.variant, strict: b64.strict });
    return r.ok ? { text: B64.bytesToText(r.bytes, b64.encoding), error: '' } : { text: '', error: t('b64.error', { offset: r.offset + 1, why: r.error }) };
  } catch (e) { return { text: '', error: String((e as Error).message) }; }
}
async function b64File(file: File): Promise<void> {
  if (!B64) return;
  if (b64.result) URL.revokeObjectURL(b64.result.url);
  b64.result = null;
  const job = { name: file.name, done: 0, total: file.size, paused: false, cancelled: false };
  b64.job = job; render();
  const CHUNK = 3 * 1024 * 1024; // a multiple of 3, so chunks encode independently
  const parts: BlobPart[] = [];
  if (b64.dir === 'encode') {
    for (let at = 0; at < file.size; at += CHUNK) {
      while (job.paused && !job.cancelled) await new Promise((r) => setTimeout(r, 200));
      if (job.cancelled) { b64.job = null; render(); return; }
      parts.push(B64.encode(new Uint8Array(await file.slice(at, at + CHUNK).arrayBuffer()), { variant: b64.variant, pad: true }));
      job.done = Math.min(file.size, at + CHUNK); render();
    }
    const out = new Blob(parts, { type: 'text/plain' });
    const original = new Uint8Array(await file.arrayBuffer());
    const back = B64.decode(await out.text(), { variant: b64.variant, strict: false });
    const [a, b] = [await B64.sha256(original), back.ok ? await B64.sha256(back.bytes) : ''];
    b64.result = { url: URL.createObjectURL(out), name: `${file.name}.b64`, info: t('b64.detected', { type: B64.sniff(original), size: file.size }), verified: a === b ? t('b64.verified', { hash: a.slice(0, 16) }) : t('b64.mismatch'), preview: '' };
  } else {
    const r = B64.decode(await file.text(), { variant: b64.variant, strict: b64.strict });
    if (!r.ok) { b64.job = null; b64.note = t('b64.error', { offset: r.offset + 1, why: r.error }); playCue('invalid'); render(); return; }
    job.done = file.size;
    const type = B64.sniff(r.bytes);
    const name = file.name.replace(/\.b64$/i, '') === file.name ? `${file.name}.bin` : file.name.replace(/\.b64$/i, '');
    // Safe preview: images as data: URLs in an <img>, text as text. Nothing is ever run.
    const preview = /^image\/(png|jpeg|gif|webp)$/.test(type) && r.bytes.length < 5e6 ? B64.buildDataUrl(type, r.bytes) : type === 'text/plain' ? B64.bytesToText(r.bytes.slice(0, 4000), 'utf-8') : '';
    b64.result = { url: URL.createObjectURL(new Blob([r.bytes as BlobPart], { type })), name, info: t('b64.detected', { type, size: r.bytes.length }), verified: '', preview };
  }
  b64.job = null; b64.note = ''; playCue('ok'); render();
}
function renderTools(): HTMLElement {
  const pick = segmented(t('tab.tools'), toolPage, [['base64', t('b64.title')], ['draw', t('draw.title')], ['api', t('api.title')]], (v) => { toolPage = v as typeof toolPage; render(); }, 'tool-page');
  if (toolPage === 'api') return renderApi(pick);
  if (toolPage === 'draw') {
    const board = h('div', { id: 'draw-board' });
    const D = (window as unknown as { MaterialDraw?: { mount(el: HTMLElement, o: { storageKey: string; say: (x: string) => string; background: () => string }): unknown } }).MaterialDraw;
    queueMicrotask(() => D?.mount(board, { storageKey: 'material-gitlab-host.drawing.v1', say: applyWording, background: () => '#fffbff' }));
    return h('section', { class: 'page page--wide', 'aria-labelledby': 'tools-title' }, h('h1', { id: 'tools-title' }, t('draw.title')), h('p', { class: 'lead' }, t('draw.lead')), pick, board);
  }
  return renderBase64(pick);
}
function renderApi(pick: HTMLElement): HTMLElement {
  const req = apiCur();
  const upd = (fn: (r: ApiReq) => void, rerender = false) => { fn(req); apiSave(); if (rerender) render(); };
  const send = async () => {
    apiBusy = true; apiNote = ''; render();
    try { apiResult = await host.apiSend(req, { environment: api.envs[api.env]?.vars, collection: api.collection.variables, global: api.globals }); playCue(apiResult.ok ? 'ok' : 'invalid'); }
    catch (e) { apiResult = { ok: false, error: String(e), missing: [] }; }
    apiBusy = false; render();
  };
  const importFile = async (f: File) => {
    try {
      const pm = JSON.parse(await f.text());
      if (!pm || !Array.isArray(pm.item)) throw new Error('not a Postman collection');
      const toKV = (l: Array<{ key?: string; value?: unknown; disabled?: boolean }> = []) => l.map((x) => ({ key: String(x.key ?? ''), value: String(x.value ?? ''), enabled: !x.disabled }));
      const reqOf = (it: { name?: string; request?: { method?: string; url?: string | { raw?: string }; header?: Array<{ key?: string; value?: unknown; disabled?: boolean }>; body?: { mode?: string; raw?: string } } }): ApiReq => ({ ...apiBlank(), name: String(it.name ?? 'Request'), method: String(it.request?.method ?? 'GET').toUpperCase(), url: typeof it.request?.url === 'string' ? it.request.url : it.request?.url?.raw ?? '', headers: toKV(it.request?.header), body: it.request?.body?.mode === 'raw' ? { mode: 'raw', raw: String(it.request.body.raw ?? ''), language: 'json' } : { mode: 'none' } });
      type It = { name?: string; item?: It[] } & Parameters<typeof reqOf>[0];
      const folders: ApiStore['collection']['folders'] = []; const items: ApiReq[] = [];
      const walk = (list: It[], path: string[]) => { for (const it of list) { if (Array.isArray(it.item)) { folders.push({ id: apiBlank().id, name: [...path, String(it.name ?? 'Folder')].join(' / '), items: it.item.filter((x) => !Array.isArray(x.item)).map(reqOf) }); walk(it.item.filter((x) => Array.isArray(x.item)), [...path, String(it.name ?? 'Folder')]); } else if (!path.length) items.push(reqOf(it)); } };
      walk(pm.item, []);
      api.collection = { name: String(pm.info?.name ?? 'Imported'), variables: toKV(pm.variable), folders, items: items.length ? items : [apiBlank()] };
      api.current = apiAll()[0].id; apiSave(); apiNote = ''; playCue('tada');
    } catch (e) { apiNote = t('api.bad', { why: (e as Error).message }); playCue('invalid'); }
    render();
  };
  const exportFile = () => {
    const out = { info: { name: api.collection.name, schema: 'https://schema.getpostman.com/json/collection/v2.1.0/collection.json' }, variable: api.collection.variables, item: [...api.collection.folders.map((f) => ({ name: f.name, item: f.items.map(pmItem) })), ...api.collection.items.map(pmItem)] };
    const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([JSON.stringify(out, null, 2)], { type: 'application/json' })); a.download = `${api.collection.name.replace(/[^A-Za-z0-9 _-]/g, '') || 'collection'}.postman_collection.json`; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 5000);
  };
  const res = apiResult;
  const tree = h('nav', { class: 'api__tree', 'aria-label': api.collection.name },
    h('div', { class: 'api__tree-head' }, h('strong', {}, api.collection.name), h('button', { type: 'button', class: 'text-btn', onclick: () => { const r = apiBlank(); api.collection.items.push(r); api.current = r.id; apiSave(); render(); } }, `+ ${t('api.new')}`)),
    ...[{ id: '', name: '', items: api.collection.items }, ...api.collection.folders].map((f) => h('div', { class: 'api__folder' },
      f.name ? h('div', { class: 'api__folder-name' }, f.name) : null,
      ...f.items.map((r) => h('button', { type: 'button', class: `api__item${r.id === req.id ? ' api__item--on' : ''}`, 'aria-current': r.id === req.id ? 'true' : 'false', onclick: () => { api.current = r.id; apiResult = null; apiSave(); render(); } }, h('span', { class: `api__m api__m--${r.method.toLowerCase()}` }, r.method), r.name)))));
  const methodSel = h('select', { 'aria-label': 'Method', class: 'api__method', onchange: (e: Event) => upd((r) => { r.method = (e.target as HTMLSelectElement).value; }, true) }, ...['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'HEAD', 'OPTIONS'].map((m) => h('option', { value: m, selected: req.method === m }, m)));
  const area = (id: string, label: string, value: string, set: (v: string) => void) => h('label', { for: id, class: 'api__area' }, label, h('textarea', { id, rows: 4, spellcheck: 'false', value, onchange: (e: Event) => { set((e.target as HTMLTextAreaElement).value); apiSave(); } }));
  const a = req.auth;
  return h('section', { class: 'page page--wide', 'aria-labelledby': 'tools-title' },
    h('h1', { id: 'tools-title' }, t('api.title')), h('p', { class: 'lead' }, t('api.lead')), pick,
    h('div', { class: 'row' },
      h('label', { class: 'tonal-btn', for: 'api-import' }, t('api.import')),
      h('input', { type: 'file', id: 'api-import', accept: '.json,application/json', class: 'visually-hidden', onchange: (e: Event) => { const f = (e.target as HTMLInputElement).files?.[0]; if (f) void importFile(f); } }),
      h('button', { type: 'button', class: 'text-btn', onclick: exportFile }, t('api.export')),
      h('label', { for: 'api-env' }, t('api.env'), h('select', { id: 'api-env', onchange: (e: Event) => { api.env = Number((e.target as HTMLSelectElement).value); apiSave(); render(); } }, ...api.envs.map((en, i) => h('option', { value: String(i), selected: i === api.env }, en.name))))),
    apiNote ? h('p', { class: 'note note--bad', role: 'alert' }, apiNote) : null,
    h('div', { class: 'api' }, tree,
      h('div', { class: 'api__main' },
        h('input', { type: 'text', class: 'api__name', 'aria-label': 'Name', value: req.name, onchange: (e: Event) => upd((r) => { r.name = (e.target as HTMLInputElement).value; }, true) }),
        h('div', { class: 'api__bar' }, methodSel,
          h('input', { type: 'text', id: 'api-url', class: 'api__url', 'aria-label': 'URL', spellcheck: 'false', value: req.url, placeholder: '{{host}}/api/v4/version', onchange: (e: Event) => upd((r) => { r.url = (e.target as HTMLInputElement).value; }), onkeydown: (e: KeyboardEvent) => { if (e.key === 'Enter') { upd((r) => { r.url = (e.target as HTMLInputElement).value; }); void send(); } } }),
          h('button', { type: 'button', class: 'filled-btn', id: 'api-send', disabled: apiBusy, onclick: () => void send() }, apiBusy ? '…' : t('api.send'))),
        h('div', { class: 'api__grid' },
          area('api-query', t('api.query'), kvText(req.query, '='), (v) => { req.query = kvParse(v, '='); }),
          area('api-headers', t('api.headers'), kvText(req.headers, ': '), (v) => { req.headers = kvParse(v, ':'); }),
          h('div', { class: 'api__area' }, t('api.auth'),
            segmented(t('api.auth'), a.type, [['none', 'None'], ['bearer', 'Bearer'], ['basic', 'Basic'], ['apikey', 'API key']], (v) => upd((r) => { r.auth = v === 'bearer' ? { type: 'bearer', token: '' } : v === 'basic' ? { type: 'basic', username: '', password: '' } : v === 'apikey' ? { type: 'apikey', key: 'X-API-Key', value: '', in: 'header' } : { type: 'none' }; }, true), 'api-auth'),
            a.type === 'bearer' ? h('input', { type: 'password', 'aria-label': 'Token', placeholder: '{{token}}', value: a.token, onchange: (e: Event) => upd(() => { a.token = (e.target as HTMLInputElement).value; }) }) : null,
            a.type === 'basic' ? h('div', { class: 'row' }, h('input', { type: 'text', 'aria-label': 'Username', placeholder: 'Username', value: a.username, onchange: (e: Event) => upd(() => { a.username = (e.target as HTMLInputElement).value; }) }), h('input', { type: 'password', 'aria-label': 'Password', placeholder: 'Password', value: a.password, onchange: (e: Event) => upd(() => { a.password = (e.target as HTMLInputElement).value; }) })) : null,
            a.type === 'apikey' ? h('div', { class: 'row' }, h('input', { type: 'text', 'aria-label': 'Key', value: a.key, onchange: (e: Event) => upd(() => { a.key = (e.target as HTMLInputElement).value; }) }), h('input', { type: 'password', 'aria-label': 'Value', value: a.value, onchange: (e: Event) => upd(() => { a.value = (e.target as HTMLInputElement).value; }) })) : null),
          h('div', { class: 'api__area' }, t('api.body'),
            segmented(t('api.body'), req.body.mode === 'raw' ? `raw-${req.body.language}` : req.body.mode, [['none', 'None'], ['raw-json', 'JSON'], ['raw-text', 'Text'], ['raw-xml', 'XML']], (v) => upd((r) => { const raw = r.body.mode === 'raw' ? r.body.raw : ''; r.body = v === 'none' ? { mode: 'none' } : { mode: 'raw', raw, language: v.slice(4) as 'json' | 'text' | 'xml' }; }, true), 'api-body-mode'),
            req.body.mode === 'raw' ? h('textarea', { rows: 5, spellcheck: 'false', 'aria-label': t('api.body'), value: req.body.raw, onchange: (e: Event) => upd((r) => { if (r.body.mode === 'raw') r.body.raw = (e.target as HTMLTextAreaElement).value; }) }) : null),
          area('api-envvars', `${t('api.env')}: ${api.envs[api.env]?.name ?? ''} · ${t('api.vars')}`, kvText(api.envs[api.env]?.vars ?? [], '='), (v) => { if (api.envs[api.env]) api.envs[api.env].vars = kvParse(v, '='); }),
          area('api-colvars', `${api.collection.name} · ${t('api.vars')}`, kvText(api.collection.variables, '='), (v) => { api.collection.variables = kvParse(v, '='); })),
        res ? h('div', { class: `api__res${res.ok ? '' : ' api__res--bad'}`, role: 'status', 'aria-live': 'polite' },
          res.ok ? h('div', { class: 'api__res-head' }, h('span', { class: `api__code api__code--${Math.floor(res.status / 100)}xx` }, `${res.status} ${res.statusText}`), h('span', {}, `${res.ms} ms`), h('span', {}, `${(res.size / 1024).toFixed(1)} KB${res.truncated ? ' (first 5 MB)' : ''}`)) : h('p', {}, t('api.bad', { why: res.error })),
          res.missing.length ? h('p', { class: 'note' }, t('api.missing', { names: res.missing.join(', ') })) : null,
          res.ok ? h('details', {}, h('summary', {}, `Headers (${res.headers.length})`), h('pre', {}, res.headers.map(([k, v]) => `${k}: ${v}`).join('\n'))) : null,
          res.ok ? h('pre', { class: 'api__body', tabindex: '0' }, prettyBody(res.body)) : null) : null)));
}
function prettyBody(text: string): string { try { return JSON.stringify(JSON.parse(text), null, 2); } catch { return text; } }
function pmItem(r: ApiReq) {
  const kvOut = (l: ApiKV[]) => l.map((x) => ({ key: x.key, value: x.value, ...(x.enabled === false ? { disabled: true } : {}) }));
  const a = r.auth;
  const auth = a.type === 'bearer' ? { type: 'bearer', bearer: [{ key: 'token', value: a.token }] } : a.type === 'basic' ? { type: 'basic', basic: [{ key: 'username', value: a.username }, { key: 'password', value: a.password }] } : a.type === 'apikey' ? { type: 'apikey', apikey: [{ key: 'key', value: a.key }, { key: 'value', value: a.value }, { key: 'in', value: a.in }] } : { type: 'noauth' };
  return { name: r.name, request: { method: r.method, header: kvOut(r.headers), url: { raw: r.url, query: kvOut(r.query) }, auth, ...(r.body.mode === 'raw' ? { body: { mode: 'raw', raw: r.body.raw, options: { raw: { language: r.body.language } } } } : {}) } };
}
// ---- Codex reset meter ------------------------------------------------------------------------
const RM_KEY = 'material-gitlab-host.codex-reset.v1';
type RmLocal = { five: number | null; week: number | null; showFive: boolean; showWeek: boolean; seen: string[]; notify: boolean; kinds: ResetKind[]; filter: string };
let rmLocal: RmLocal = (() => { const base: RmLocal = { five: null, week: null, showFive: true, showWeek: true, seen: [], notify: true, kinds: ['reset', 'banked', 'boost', 'unlock', 'credits', 'note'], filter: '' }; try { return { ...base, ...JSON.parse(localStorage.getItem(RM_KEY) || '{}') }; } catch { return base; } })();
let rm: ResetState | null = null;
let rmFirst = true;
const rmSave = () => { try { localStorage.setItem(RM_KEY, JSON.stringify(rmLocal)); } catch { /* storage blocked */ } };
const RM_KINDS: Record<ResetKind, { icon: string; cls: string }> = { reset: { icon: '↻', cls: 'rk--reset' }, banked: { icon: '⛁', cls: 'rk--banked' }, boost: { icon: '⚡', cls: 'rk--boost' }, unlock: { icon: '🔓', cls: 'rk--unlock' }, credits: { icon: '◎', cls: 'rk--credits' }, note: { icon: '✎', cls: 'rk--note' } };
function rmSince(ms: number): string { const m = Math.max(0, Math.floor(ms / 60000)); const d = Math.floor(m / 1440); const hh = Math.floor((m % 1440) / 60); return d ? `${d}d ${hh}h` : hh ? `${hh}h ${m % 60}m` : `${m % 60}m`; }
function rmLastReset(): number | null { const ev = (rm?.events ?? []).filter((e) => e.kind === 'reset').map((e) => e.at); const a = rm?.forecast?.lastResetAt ?? null; const m = ev.length ? Math.max(...ev) : null; return a == null ? m : m == null ? a : Math.max(a, m); }
function rmApply(next: unknown): void {
  rm = next as ResetState;
  const fresh = (rm?.events ?? []).filter((e) => !rmLocal.seen.includes(e.id));
  if (fresh.length) {
    // On the very first read, everything already there counts as seen: only later events celebrate.
    if (!rmFirst || rmLocal.seen.length) for (const e of fresh.slice(0, 3)) if (rmLocal.notify && rmLocal.kinds.includes(e.kind)) { toast(t('rm.new', { what: `${t(`rm.k.${e.kind}`)} · ${e.summary.slice(0, 80)}` }), e.kind === 'reset' ? 'ok' : 'info'); if (e.kind === 'reset') playCue('tada'); }
    rmLocal.seen = [...fresh.map((e) => e.id), ...rmLocal.seen].slice(0, 300); rmSave();
  }
  rmFirst = false;
  render();
}
try { void host.resetState().then(rmApply).catch(() => undefined); host.onResetUpdate(rmApply); } catch { /* an older preload without the meter */ }
let rmWanted = false;
function rmWant(on: boolean): void { if (on === rmWanted) return; rmWanted = on; void host.resetWant(on || rmLocal.notify).catch(() => undefined); }
function rmCredit(): HTMLElement { return h('a', { class: 'rm__credit', href: '#', onclick: (e: Event) => { e.preventDefault(); void host.openExternal('https://codex-reset.com/'); } }, t('rm.credit')); }
function rmWindow(key: string, at: number | null, len: number, show: boolean, set: (v: number | null) => void, id: string): HTMLElement | null {
  if (!show) return null;
  const now = Date.now(); const left = at == null ? null : at - now;
  const pct = at == null ? 0 : left! <= 0 ? 100 : Math.max(0, Math.min(100, Math.round(100 - (left! / len) * 100)));
  const local = (v: number | null) => { if (v == null) return ''; const d = new Date(v); const p = (n: number) => String(n).padStart(2, '0'); return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}`; };
  return h('div', { class: 'rm__card' },
    h('div', { class: 'rm__label' }, t(key)),
    h('div', { class: 'rm__value' }, at == null ? '–' : left! <= 0 ? t('rm.passed') : rmSince(left!)),
    h('div', { class: 'rm__bar', role: 'progressbar', 'aria-valuemin': '0', 'aria-valuemax': '100', 'aria-valuenow': String(pct), 'aria-label': t(key) }, h('span', { style: `width:${pct}%` })),
    h('label', { class: 'rm__label', for: id }, t('rm.typed')),
    h('input', { type: 'datetime-local', id, value: local(at), onchange: (e: Event) => { const v = (e.target as HTMLInputElement).value; set(v ? new Date(v).getTime() : null); rmSave(); render(); } }));
}
function renderResetMini(): HTMLElement {
  const last = rmLastReset();
  const c = rm?.forecast && rm.readAt && Date.now() - rm.readAt < 86400000 ? rm.forecast.chance24 : null;
  return h('button', { type: 'button', class: 'rm-mini', onclick: () => activate('reset') },
    h('span', { class: 'rm-mini__icon', 'aria-hidden': 'true' }, '↻'),
    h('span', {}, h('strong', {}, t('tab.reset')), h('span', { class: 'muted' }, ` · ${last ? `${t('rm.since')}: ${rmSince(Date.now() - last)}` : t('rm.none')}${c != null ? ` · ${t('rm.c24')} ${c}%` : ''}`)),
    h('span', { class: 'rm__credit' }, t('rm.credit')));
}
function renderResetMeter(): HTMLElement {
  queueMicrotask(() => rmWant(true));
  const last = rmLastReset();
  const fresh = rm?.readAt != null && Date.now() - rm.readAt < 86400000;
  const f = rm?.forecast;
  let rx: RegExp | null = null; let rxBad = false;
  if (rmLocal.filter) { try { rx = new RegExp(rmLocal.filter, 'i'); } catch { rxBad = true; } }
  const events = (rm?.events ?? []).filter((e) => rmLocal.kinds.includes(e.kind) && (!rx || rx.test(`${e.kind} ${e.summary}`)));
  const chance = (label: string, v: number | null | undefined) => h('div', { class: 'rm__chance' }, h('span', { class: 'rm__label' }, label), h('span', { class: 'rm__big' }, fresh && v != null ? `${v}%` : '–'));
  return h('section', { class: 'page page--wide', 'aria-labelledby': 'rm-title' },
    h('h1', { id: 'rm-title' }, t('tab.reset')),
    h('p', { class: 'lead' }, t('rm.lead')),
    rm?.error && rm.readAt ? h('p', { class: 'note', role: 'status' }, t('rm.lastKnown', { when: new Date(rm.readAt).toLocaleString() }), ' ', h('button', { type: 'button', class: 'text-btn', onclick: async () => rmApply(await host.resetRefresh()) }, t('rm.try'))) : null,
    rm?.error && !rm.readAt ? h('p', { class: 'note', role: 'status' }, t('rm.none'), ' ', h('button', { type: 'button', class: 'text-btn', onclick: async () => rmApply(await host.resetRefresh()) }, t('rm.try'))) : null,
    h('div', { class: 'rm' },
      h('div', { class: 'rm__card rm__card--hero' },
        h('div', { class: 'rm__label' }, t('rm.since')),
        h('div', { class: 'rm__big' }, last ? rmSince(Date.now() - last) : '–'),
        last ? h('div', { class: 'muted' }, new Date(last).toLocaleString()) : h('div', { class: 'muted' }, t('rm.none')),
        rmCredit()),
      rmWindow('rm.5h', rmLocal.five, 5 * 3600000, rmLocal.showFive, (v) => { rmLocal.five = v; }, 'rm-five'),
      rmWindow('rm.week', rmLocal.week, 7 * 86400000, rmLocal.showWeek, (v) => { rmLocal.week = v; }, 'rm-week'),
      h('div', { class: 'rm__card' },
        h('div', { class: 'rm__label' }, t('rm.chance')),
        h('div', { class: 'rm__chances' }, chance(t('rm.c24'), f?.chance24), chance(t('rm.c48'), f?.chance48)),
        h('div', { class: 'muted' }, [f?.confidence, rm?.readAt ? t('rm.read', { when: new Date(rm.readAt).toLocaleString() }) : ''].filter(Boolean).join(' · ')),
        h('div', { class: 'muted' }, t('rm.guess')),
        rmCredit())),
    h('div', { class: 'row' },
      h('button', { type: 'button', class: 'tonal-btn', onclick: () => { rmLocal.five = Date.now() + 5 * 3600000; rmSave(); render(); } }, t('rm.startNow')),
      h('button', { type: 'button', class: 'text-btn', onclick: () => { rmLocal.five = null; rmLocal.week = null; rmSave(); render(); } }, t('rm.clear'))),
    switchRow(t('rm.5h'), rmLocal.showFive, (v) => { rmLocal.showFive = v; rmSave(); render(); }, 'rm-show-five'),
    switchRow(t('rm.week'), rmLocal.showWeek, (v) => { rmLocal.showWeek = v; rmSave(); render(); }, 'rm-show-week'),
    switchRow(t('rm.off'), rm?.enabled !== false, async (v) => rmApply(await host.resetEnabled(v)), 'rm-enabled'),
    switchRow(t('rm.notify'), rmLocal.notify, (v) => { rmLocal.notify = v; rmSave(); void host.resetWant(rmWanted || v); render(); }, 'rm-notify'),
    h('h2', {}, t('rm.updates'), ' ', rmCredit()),
    h('div', { class: 'row', role: 'group', 'aria-label': t('rm.updates') }, ...(Object.keys(RM_KINDS) as ResetKind[]).map((k) => h('button', { type: 'button', class: `chip rk ${RM_KINDS[k].cls}${rmLocal.kinds.includes(k) ? ' chip--on' : ''}`, 'aria-pressed': String(rmLocal.kinds.includes(k)), onclick: () => { rmLocal.kinds = rmLocal.kinds.includes(k) ? rmLocal.kinds.filter((x) => x !== k) : [...rmLocal.kinds, k]; rmSave(); render(); } }, `${RM_KINDS[k].icon} ${t(`rm.k.${k}`)}`))),
    h('label', { for: 'rm-filter', class: 'visually-hidden' }, t('rm.filter')),
    h('input', { type: 'search', id: 'rm-filter', placeholder: t('rm.filter'), value: rmLocal.filter, 'aria-invalid': String(rxBad), onchange: (e: Event) => { rmLocal.filter = (e.target as HTMLInputElement).value; rmSave(); render(); } }),
    h('ol', { class: 'rm__events' }, ...events.map((e, i) => h('li', { class: `rm__event ${RM_KINDS[e.kind].cls}`, style: `--i:${i}` },
      h('span', { class: 'rm__kind' }, `${RM_KINDS[e.kind].icon} ${t(`rm.k.${e.kind}`)}`),
      h('span', { class: 'rm__when' }, new Date(e.at).toLocaleString()),
      h('span', { class: 'rm__sum' }, e.summary),
      e.url ? h('button', { type: 'button', class: 'text-btn', onclick: () => void host.openExternal(e.url!) }, '↗') : null))));
}
function renderBase64(pick: HTMLElement): HTMLElement {
  const seg = (label: string, value: string, opts: Array<[string, string]>, set: (v: string) => void, id: string) => segmented(label, value, opts, (v) => { set(v); render(); }, id);
  const out = b64.mode === 'file' ? { text: '', error: '' } : b64Output();
  const job = b64.job;
  return h('section', { class: 'page page--wide', 'aria-labelledby': 'tools-title' },
    h('h1', { id: 'tools-title' }, t('b64.title')),
    h('p', { class: 'lead' }, t('b64.lead')),
    pick,
    h('div', { class: 'field b64' },
      seg(t('b64.title'), b64.mode, [['text', t('b64.text')], ['file', t('b64.file')], ['data', t('b64.data')]], (v) => { b64.mode = v as typeof b64.mode; }, 'b64-mode'),
      seg(t('b64.encode'), b64.dir, [['encode', t('b64.encode')], ['decode', t('b64.decode')]], (v) => { b64.dir = v as typeof b64.dir; }, 'b64-dir'),
      b64.mode !== 'data' ? seg(t('b64.variant'), b64.variant, [['standard', t('b64.standard')], ['url', t('b64.url')], ['mime', t('b64.mime')]], (v) => { b64.variant = v; }, 'b64-variant') : null,
      b64.mode !== 'data' ? h('div', { class: 'row' },
        b64.dir === 'encode' ? switchRow(t('b64.pad'), b64.pad, (v) => { b64.pad = v; render(); }, 'b64-pad') : switchRow(t('b64.strict'), b64.strict, (v) => { b64.strict = v; render(); }, 'b64-strict'),
        b64.mode === 'text' ? h('label', { for: 'b64-encoding' }, t('b64.encoding'), h('select', { id: 'b64-encoding', onchange: (e: Event) => { b64.encoding = (e.target as HTMLSelectElement).value; render(); } },
          ...[['utf-8', 'UTF-8'], ['utf-16le', 'UTF-16 LE'], ['latin1', 'Latin-1']].map(([v, l]) => h('option', { value: v, selected: b64.encoding === v }, l)))) : null) : null,
      b64.mode === 'file'
        ? h('div', {},
          h('label', { class: 'filled-btn', for: 'b64-file' }, t('b64.pick')),
          h('input', { type: 'file', id: 'b64-file', class: 'visually-hidden', onchange: (e: Event) => { const f = (e.target as HTMLInputElement).files?.[0]; if (f) void b64File(f); } }),
          job ? h('div', { class: 'b64__job', role: 'status' },
            h('div', { class: 'soon__bar', role: 'progressbar', 'aria-valuemin': 0, 'aria-valuemax': job.total, 'aria-valuenow': job.done }, h('span', { style: `width:${job.total ? Math.round((job.done / job.total) * 100) : 100}%` })),
            h('p', { class: 'muted small' }, `${job.name} · ${t('b64.progress', { done: (job.done / 1e6).toFixed(1), total: (job.total / 1e6).toFixed(1) })}`),
            h('button', { type: 'button', class: 'tonal-btn', onclick: () => { job.paused = !job.paused; render(); } }, job.paused ? t('b64.resume') : t('b64.pause')),
            h('button', { type: 'button', class: 'text-btn', onclick: () => { job.cancelled = true; } }, t('b64.cancel'))) : null,
          b64.note ? h('p', { class: 'error', role: 'alert' }, b64.note) : null,
          b64.result ? h('div', { class: 'b64__result' },
            h('p', {}, b64.result.info),
            b64.result.verified ? h('p', { class: 'muted' }, b64.result.verified) : null,
            b64.result.preview.startsWith('data:image/') ? h('img', { src: b64.result.preview, alt: b64.result.name, class: 'b64__preview' }) : b64.result.preview ? h('pre', { class: 'b64__preview' }, b64.result.preview) : null,
            h('a', { class: 'filled-btn', href: b64.result.url, download: b64.result.name }, t('b64.save', { name: b64.result.name }))) : null)
        : h('div', { class: 'b64__io' },
          h('label', { for: 'b64-in' }, t('b64.input')),
          h('textarea', { id: 'b64-in', rows: 8, spellcheck: 'false', oninput: (e: Event) => { b64.input = (e.target as HTMLTextAreaElement).value; const o = b64Output(); ($('#b64-out') as HTMLTextAreaElement).value = o.text; const err = $('#b64-err'); err.textContent = o.error; err.hidden = !o.error; } }, b64.input),
          h('label', { for: 'b64-out' }, t('b64.output')),
          h('textarea', { id: 'b64-out', rows: 8, readonly: true, spellcheck: 'false' }, out.text),
          h('p', { class: 'error', id: 'b64-err', role: 'alert', hidden: !out.error }, out.error),
          h('button', { type: 'button', class: 'tonal-btn', onclick: async () => { await navigator.clipboard.writeText(($('#b64-out') as HTMLTextAreaElement).value); toast(t('b64.copied'), 'ok'); } }, t('b64.copy')))));
}

// ---- Offline documentation (site/docs bundled at build time) -------------------------------
type Doc = { id: string; title: string; file: string; body: string };
const DOCS: Doc[] = (window as unknown as { MATERIAL_DOCS?: Doc[] }).MATERIAL_DOCS ?? [];
const MD = (window as unknown as { MaterialMarkdown?: { markdownToHtml: (m: string) => string; articleHasOwnTitle: (m: string) => boolean } }).MaterialMarkdown;
let docQuery = '';
let docOpen = DOCS[0]?.id ?? '';
function renderDocs(): HTMLElement {
  let rx: RegExp | null = null;
  let bad = false;
  if (docQuery) { try { rx = new RegExp(docQuery, 'i'); } catch { bad = true; } }
  const shown = rx ? DOCS.filter((d) => rx!.test(d.title) || rx!.test(d.body)) : DOCS;
  const current = DOCS.find((d) => d.id === docOpen) ?? shown[0];
  const article = h('article', { class: 'doc-article', id: 'doc-article' });
  if (current && MD) {
    article.innerHTML = (MD.articleHasOwnTitle(current.body) ? '' : `<h2>${current.title.replace(/[&<>]/g, '')}</h2>`) + MD.markdownToHtml(current.body);
    // Links to other articles open inside the app; web links open in the browser.
    article.querySelectorAll('a').forEach((a) => {
      const href = a.getAttribute('href') || '';
      const target = DOCS.find((d) => href.replace(/^(\.\/|docs\/)/, '').split('#')[0] === d.file);
      a.addEventListener('click', (e) => { e.preventDefault(); if (target) { docOpen = target.id; render(); } else if (/^https?:/.test(href)) void host.openExternal(href); });
    });
  }
  return h('section', { class: 'page page--wide', 'aria-labelledby': 'docs-title' },
    h('h1', { id: 'docs-title' }, t('docs.title')),
    h('p', { class: 'lead' }, t('docs.lead')),
    h('div', { class: 'docs' },
      h('nav', { class: 'docs__list', 'aria-label': t('docs.title') },
        h('input', { type: 'search', id: 'docs-search', 'aria-label': t('docs.search'), placeholder: t('docs.search'), value: docQuery,
          oninput: (e: Event) => { docQuery = (e.target as HTMLInputElement).value; render(); const el = $('#docs-search') as HTMLInputElement; el.focus(); el.setSelectionRange(el.value.length, el.value.length); } }),
        bad ? h('p', { class: 'error', role: 'alert' }, t('docs.bad')) : null,
        h('p', { class: 'muted small', role: 'status' }, t('docs.count', { n: shown.length, total: DOCS.length })),
        shown.length ? h('ul', {}, ...shown.map((d, i) => h('li', { style: `--i:${i}` }, h('button', { type: 'button', class: `docs__item${current?.id === d.id ? ' docs__item--on' : ''}`, 'aria-current': current?.id === d.id ? 'page' : undefined, onclick: () => { docOpen = d.id; render(); } }, d.title)))) : h('p', { class: 'muted' }, t('docs.none'))),
      article));
}

// ---- Frequently asked questions (shared with the site and GitLab Instant) -------------------
type FaqItem = { id: string; q: { en: string; yue: string }; a: { en: string; yue: string } };
const faqItems: FaqItem[] = (window as unknown as { MATERIAL_FAQ?: FaqItem[] }).MATERIAL_FAQ ?? [];
function faqText(part: { en: string; yue: string }): string {
  return prefs.lang === 'yue' ? part.yue : prefs.lang === 'both' ? `${part.en} · ${part.yue}` : part.en;
}
function renderFaq(): HTMLElement {
  return h('section', { class: 'page page--wide', 'aria-labelledby': 'faq-title' },
    h('h1', { id: 'faq-title' }, t('faq.title')),
    faqItems.length
      ? h('div', { class: 'faq-list' }, ...faqItems.map((item, i) => h('details', { class: 'faq-item field', id: `faq-${item.id}`, style: `--i:${i}` },
        h('summary', {}, faqText(item.q)), h('p', {}, faqText(item.a)))))
      : h('p', { class: 'muted' }, t('faq.missing')));
}

function renderConfusion(): HTMLElement {
  const running = state.running;
  return h(
    'section',
    { class: 'page page--wide', 'aria-labelledby': 'cf-title' },
    h('h1', { id: 'cf-title', 'aria-label': t('cf.label') }, '🐤'),
    h('p', { class: 'lead' }, t('cf.title')),
    h('div', { class: 'cf-grid' },
      h('div', { class: 'field' },
        h('h2', {}, t('cf.running')),
        running ? renderProgress(running) : h('p', { class: 'muted' }, t('cf.idle'))),
      h('div', { class: 'field' },
        h('h2', {}, t('cf.queue')),
        state.queue.length
          ? h('ol', { class: 'cf-list' }, ...state.queue.map((item, i) => h('li', {},
            h('span', {}, actionLabel(item.action), h('span', { class: 'muted small' }, ` · ${t('cf.after', { after: actionLabel(i === 0 ? running ?? item.action : state.queue[i - 1].action) })}`)),
            h('button', { type: 'button', class: 'text-btn', onclick: () => { state.queue.splice(i, 1); render(); } }, t('cf.remove')))))
          : h('p', { class: 'muted' }, t('cf.queueEmpty'))),
      h('div', { class: 'field' },
        h('h2', {}, t('cf.problems')),
        state.failures.length
          ? h('ul', { class: 'cf-list' }, ...state.failures.map((f) => h('li', {},
            h('span', {}, t('cf.failed', { action: actionLabel(f.action), time: f.at, code: f.code })),
            h('span', { class: 'row' },
              h('button', { type: 'button', class: 'tonal-btn', onclick: () => run(f.action) }, t('cf.retry')),
              h('button', { type: 'button', class: 'text-btn', onclick: () => activate('logs') }, t('cf.logs'))))))
          : h('p', { class: 'muted' }, t('cf.noProblems')),
        state.failures.length ? h('button', { type: 'button', class: 'text-btn', onclick: () => { state.failures = []; render(); } }, t('cf.clear')) : null),
    ),
  );
}

function render(): void {
  applyDocument();
  document.querySelectorAll<HTMLElement>('[data-t]').forEach((el) => { el.textContent = t(el.dataset.t as string); });
  document.querySelectorAll<HTMLElement>('[data-t-label]').forEach((el) => el.setAttribute('aria-label', t(el.dataset.tLabel as string)));
  renderStrip();
  const main = $('#main');
  const def = TABS.find((tab) => tab.id === prefs.tabs.active);
  main.setAttribute('aria-labelledby', '');
  main.replaceChildren(def ? def.render() : h('section', { class: 'page' }, h('p', {}, t('strip.nothing')), h('button', { type: 'button', class: 'filled-btn', onclick: () => { prefs.tabs.closed = []; save(); render(); } }, t('strip.openEvery'))));
  renderBanner();
}

// ---- Boot ----------------------------------------------------------------------------------
document.querySelectorAll<HTMLElement>('[data-wc]').forEach((btn) =>
  btn.addEventListener('click', () => host.windowControl(btn.dataset.wc as 'minimize' | 'maximize' | 'close')),
);
$('#titlebar').addEventListener('dblclick', (e) => { if ((e.target as HTMLElement).closest('button')) return; host.windowControl('maximize'); });
$('#palette-open').addEventListener('click', openPalette);
document.addEventListener('keydown', (e) => {
  if (e.ctrlKey && e.shiftKey && e.key.toLowerCase() === 'f') {
    e.preventDefault();
    if ($('#palette').hidden) openPalette();
    else closePalette(true);
  }
});
matchMedia('(prefers-color-scheme: dark)').addEventListener('change', applyDocument);
setInterval(() => {
  if (!prefs.adhd.timer) return;
  const s = Math.floor((Date.now() - state.startedAt) / 1000);
  $('#timer').textContent = `⏱ ${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
}, 1000);

// The clean-up reminder's first 3 hours start at first launch, then it checks every minute.
if (!prefs.mess.lastAt) { prefs.mess.lastAt = Date.now(); save(); }
setInterval(checkMess, 60 * 1000);
setTimeout(() => void pollBuilding(), 3000);
setInterval(() => void pollBuilding(), 2 * 60 * 1000);
setTimeout(checkMess, 5000);

void refreshProblems();
void host.readVocabulary().then((r) => { setVocabulary(r); render(); }).catch(() => undefined);

reconcileTabs();
if (!prefs.setup.done && prefs.tabs.active === 'overview' && !userSet.has('tabs.active')) prefs.tabs.active = 'setup';
render();
void (async () => {
  await refreshInfo();
  state.update = state.info?.update || state.update;
  if (state.info?.running) state.running = state.info.running;
  render();
  if (state.info?.platform === 'win32' && state.info.hasEnv) void run('health');
  setTimeout(() => void maybeDimSum(), 1200);
})();
