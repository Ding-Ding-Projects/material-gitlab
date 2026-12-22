// Strings for the Material feature layer in English and playful Hong Kong Cantonese.
// `t(key, language)` returns one string; in bilingual mode it returns "English · 廣東話".
// Funny level changes voice only: every entry keeps the same facts at every level.

const STRINGS = {
  language: ['Language', '語言'],
  english: ['English', '英文'],
  cantonese: ['廣東話', '廣東話'],
  both: ['Both', '兩樣都要'],
  accessibility: ['Accessibility', '無障礙'],
  textSize: ['Text size', '字體大小'],
  smaller: ['Smaller text', '細啲'],
  larger: ['Larger text', '大啲'],
  highContrast: ['High contrast', '高對比'],
  reduceMotion: ['Reduce motion', '減少動畫'],
  focusRing: ['Always show focus ring', '一直顯示焦點框'],
  largerTargets: ['Larger targets', '大啲嘅掣'],
  keyboardHelp: ['Keyboard help', '鍵盤說明'],
  hideMenu: ['Hide this menu', '收埋呢個選單'],
  hideMenuHint: ['Settings brings it back', '喺設定可以攞返出嚟'],
  adhdModes: ['ADHD modes', 'ADHD 模式'],
  adhdIntro: [
    'Five separate modes. Each is off until you turn it on, and none turns on another.',
    '五個獨立模式，預設全部熄，開一個唔會連累其他。',
  ],
  focus: ['Focus', '專注'],
  focusHelp: [
    'Dims navigation and everything but the page you are on.',
    '除咗而家呢頁，其他全部調暗。',
  ],
  lowStimulation: ['Low stimulation', '低刺激'],
  lowStimulationHelp: [
    'Removes motion and non-status color accents.',
    '冇晒動畫同唔係狀態用嘅顏色。',
  ],
  timeAwareness: ['Time awareness', '時間感'],
  timeAwarenessHelp: ['Shows how long you have been on this page.', '顯示你喺呢頁逗留咗幾耐。'],
  oneThing: ['One thing at a time', '一次一樣嘢'],
  oneThingHelp: [
    'Shows one suggested next step from your To-Do List.',
    '由待辦清單揀一樣下一步俾你。',
  ],
  momentum: ['Momentum', '順勢'],
  momentumHelp: [
    'On the To-Do List, marking one done moves you straight to the next.',
    '喺待辦清單剔完一樣，即刻跳去下一樣。',
  ],
  whatsNext: ["What's next: your To-Do List", '下一步：睇吓待辦清單'],
  elapsed: ['Time on this page', '喺呢頁嘅時間'],
  features: ['Material features', 'Material 功能'],
  setup: ['Setup', '設定精靈'],
  dimSum: ['Dim sum surprise', '點心驚喜'],
  dimSumAlwaysOn: ['Always on. About 1 in 10 page loads.', '永遠開住，大約十次有一次。'],
  dimSumNiceTry: [
    'Nice try. Dim sum surprise cannot be turned off.',
    '想熄？冇得熄㗎，點心驚喜係永久嘅。',
  ],
  dimSumHello: ['Dim sum surprise', '飲茶時間到！'],
  dimSumImageUnavailable: [
    'Photo unavailable offline. It loads from the public dim sum catalog.',
    '離線睇唔到相，相係由公開點心目錄載入。',
  ],
  notifications: ['Notifications', '通知'],
  notificationCentre: ['Notification centre', '通知中心'],
  noNotifications: ['Nothing yet. Dismissed messages land here.', '暫時冇嘢，閂咗嘅訊息會留喺度。'],
  clearAll: ['Clear all', '全部清除'],
  exportSettings: ['Export settings', '匯出設定'],
  exportHelp: [
    'Downloads your Material settings as JSON (UTF-8). Locks and secrets are never included.',
    '下載你嘅 Material 設定（JSON，UTF-8），唔會包鎖同秘密。',
  ],
  funnyEnglish: ['English funny level', '英文搞笑程度'],
  funnyCantonese: ['Cantonese funny level', '廣東話搞笑程度'],
  funnyHelp: [
    '1 fully serious, 5 maximum playfulness. Facts never change.',
    '1 最正經，5 最搞笑，事實唔會變。',
  ],
  theme: ['Theme', '主題'],
  light: ['Light', '淺色'],
  dark: ['Dark', '深色'],
  system: ['System', '跟系統'],
  density: ['Density', '密度'],
  look: ['Look', '外觀'],
  lookMaterial: ['Material', 'Material'],
  lookClassic: ['Classic', '經典'],
  lookHelp: [
    'Classic swaps every Material style for plain system controls with no animation, so pages use less memory. Every feature stays.',
    '經典會將所有 Material 樣式換成普通系統控制項，冇動畫，用少啲記憶體。所有功能照用。',
  ],
  compact: ['Compact', '緊湊'],
  comfortable: ['Comfortable', '舒適'],
  spacious: ['Spacious', '寬鬆'],
  seedColor: ['Seed color', '主色'],
  defaultValue: ['Default', '預設'],
  setByYou: ['Set by you', '你設定嘅'],
  back: ['Back', '上一步'],
  next: ['Next', '下一步'],
  skip: ['Skip this step', '跳過呢步'],
  saveLater: ['Save and finish later', '儲存，遲啲再做'],
  finish: ['Open my workspace', '打開我嘅工作區'],
  stepOf: ['Step %{n} of %{total}', '第 %{n} 步，共 %{total} 步'],
  optional: ['optional', '可選'],
  setupTitleLanguage: [
    'How should Material GitLab talk to you?',
    'Material GitLab 應該點同你講嘢？',
  ],
  setupTitleAppearance: ['Pick a look', '揀個樣'],
  setupTitleAccess: ['Make it comfortable', '用得舒服啲'],
  setupTitleDone: ['All set', '搞掂晒'],
  setupDoneBody: [
    'Your choices are saved on this device. Change them any time from the features rail.',
    '設定已經儲咗喺呢部機，隨時喺底部功能列改。',
  ],
  resumeSetup: ['Resume setup', '繼續設定'],
  close: ['Close', '關閉'],
  saved: ['Saved', '已儲存'],
  saveFailed: [
    'Could not save. Your browser storage may be full or blocked.',
    '儲存唔到，瀏覽器儲存空間可能滿咗或者被封鎖。',
  ],
  ctrlShiftF: ['Ctrl Shift F: command palette', 'Ctrl Shift F：指令面板'],
  history: ['Local history', '本機紀錄'],
  historyCount: ['%{n} saved changes', '%{n} 個已儲存變更'],
  open: ['Open', '打開'],
  more: ['More', '更多'],
  schoolMode: ['School mode', '學校模式'],
  schoolHelp: [
    'English only, funny levels 1, no dim sum and no personal wording on this device until turned off with your PIN. A comfort lock, not security.',
    '開咗之後呢部機只用英文、搞笑程度 1、冇點心、冇個人字眼，要用 PIN 先熄到。只係舒適鎖，唔係保安。',
  ],
  schoolOn: ['School mode is on', '學校模式開緊'],
  setPin: ['PIN to turn it off (4 to 12 digits)', '熄嘅時候要用嘅 PIN（4 至 12 位數字）'],
  enterPin: ['Enter the PIN to turn it off', '輸入 PIN 熄佢'],
  turnOn: ['Turn on', '開'],
  turnOff: ['Turn off', '熄'],
  pinRejected: ['That PIN did not match.', 'PIN 唔啱。'],
  pinInvalid: ['Use 4 to 12 digits.', '要 4 至 12 位數字。'],
  wording: ['Personal wording', '個人字眼'],
  wordingHelp: [
    'Upload a JSON file that replaces feature labels by key. It stays on this device and is never exported.',
    '上載 JSON 檔，按 key 換走功能標籤，只留喺呢部機，唔會匯出。',
  ],
  wordingLoaded: ['Personal wording applied: %{n} entries', '個人字眼已套用：%{n} 項'],
  wordingEmpty: ['No file loaded. Original wording is shown.', '未載入檔案，顯示原本字眼。'],
  upload: ['Upload JSON', '上載 JSON'],
  clear: ['Clear', '清除'],
  nameLogo: ['Name', '名稱'],
  displayName: ['Display name', '顯示名稱'],
  displayNameHelp: [
    'Changes what this instance calls itself in the browser tab and sidebar. Package names, data and update paths keep the shipped name.',
    '只改瀏覽器分頁同側邊欄顯示嘅名，套件名、資料同更新路徑唔變。',
  ],
  reset: ['Reset', '重設'],
  color: ['Color', '顏色'],
  colorHelp: [
    'Any color. Values translate live between formats; contrast is checked against the surface.',
    '任揀顏色，各種格式即時轉換，仲會檢查對比度。',
  ],
  contrast: ['Contrast with white text', '同白字嘅對比'],
  contrastOk: ['passes 4.5:1', '過咗 4.5:1'],
  contrastLow: ['below 4.5:1 for small text', '細字低過 4.5:1'],
  extensions: ['Extensions', '擴充功能'],
  extensionsHelp: [
    'Built-in extensions run in this page with the permissions listed. Secrets and tokens are never passed to them.',
    '內置擴充功能喺呢頁運行，只有列出嘅權限，秘密同 token 永遠唔會交俾佢哋。',
  ],
  searchExtensions: ['Search extensions', '搜尋擴充功能'],
  permissions: ['Permissions', '權限'],
  shaCopied: ['Commit SHA copied', '已複製 commit SHA'],
  locks: ['Locks', '鎖'],
  locksHelp: [
    'Just for fun, not security. Forgot it? Delete this site’s data in your browser: that clears every lock at once.',
    '純粹玩吓，唔係保安。唔記得？喺瀏覽器刪除呢個網站嘅資料，所有鎖即刻清晒。',
  ],
  lockSomething: ['Lock something', '鎖住啲嘢'],
  lockWhat: ['What to lock', '鎖邊樣'],
  lockWith: ['Unlock with', '用乜嘢解鎖'],
  pin: ['PIN', 'PIN'],
  password: ['Password', '密碼'],
  totp: ['Authenticator code', '驗證器代碼'],
  pinHint: ['4 to 12 digits', '4 至 12 位數字'],
  passwordHint: ['At least 6 characters', '最少 6 個字'],
  pairAuthenticator: [
    'Scan this in your authenticator app, then type the current code to confirm.',
    '用驗證器 app 掃描，再輸入而家個代碼確認。',
  ],
  secretKey: ['Secret key', '密鑰'],
  confirmCode: ['Current code', '而家個代碼'],
  codeWrong: ['That code did not match. Check your phone clock.', '代碼唔啱，睇吓部手機嘅時間。'],
  lockIt: ['Lock it', '鎖住'],
  locked: ['Locked', '鎖咗'],
  noLocks: ['Nothing is locked.', '冇嘢鎖住。'],
  unlock: ['Unlock', '解鎖'],
  unlockTitle: ['Unlock %{name}', '解鎖 %{name}'],
  triesLeft: ['%{n} tries left before a wait.', '仲有 %{n} 次機會，之後要等。'],
  waitFor: [
    'Wait %{s} s, or climb the unlock ladder to skip the wait.',
    '等 %{s} 秒，或者玩解鎖階梯跳過等待。',
  ],
  wrongValue: ['That did not match.', '唔啱。'],
  invalidPin: ['PIN must be 4 to 12 digits.', 'PIN 要 4 至 12 位數字。'],
  invalidPassword: ['Password must be at least 6 characters.', '密碼最少 6 個字。'],
  ladder: ['Unlock ladder', '解鎖階梯'],
  ladderHelp: [
    'Skips the wait, never the lock. Tries are not refunded. %{n} climbs left this hour.',
    '只會跳過等待，唔會解鎖，機會唔會退返。呢個鐘仲可以玩 %{n} 次。',
  ],
  climb: ['Climb', '開始'],
  rungDimsum: ['Which dish is this?', '呢個係咩點心？'],
  rungSums: ['Answer all 10 sums', '答晒 10 條加數'],
  rungMoles: ['Hit 15 moles in 30 seconds', '30 秒內打中 15 隻地鼠'],
  rungClock: ['What time does the clock show?', '個鐘顯示幾點？'],
  check: ['Check', '檢查'],
  notQuite: ['Not quite. Try this rung again.', '差少少，再試呢級。'],
  ladderDone: ['Wait skipped. Now enter your unlock details.', '等待已跳過，而家輸入解鎖資料。'],
  mole: ['Mole', '地鼠'],
  hits: ['%{n} of 15 hits, %{s} s left', '打中 %{n}/15，剩 %{s} 秒'],
  supportTickets: ['Support Tickets', '支援工單'],
  ticketsHelp: [
    'A pretend help desk. Nothing is sent anywhere and nobody reads these.',
    '扮嘢嘅客服台，乜都唔會傳出去，亦冇人會睇。',
  ],
  newTicket: ['New ticket', '新工單'],
  ticketSubject: ['What happened?', '發生咩事？'],
  ticketReply: [
    'Agent Siu Mai: Have you tried remembering harder? The real fix: delete this site’s data in your browser settings.',
    '燒賣客服：試過用力啲諗未？真正方法：喺瀏覽器設定刪除呢個網站嘅資料。',
  ],
  resolve: ['Mark resolved', '標記已解決'],
  resolved: ['resolved', '已解決'],
  schedules: ['Schedules', '時間表'],
  schedulesHelp: [
    'Change settings automatically during a time window on chosen days. Uses this computer’s clock.',
    '喺指定日子嘅時段自動轉設定，用呢部電腦嘅時間。',
  ],
  ruleLabel: ['Name', '名稱'],
  from: ['From', '由'],
  until: ['Until', '到'],
  days: ['Days', '日子'],
  sets: ['Sets', '設定'],
  addRule: ['Add rule', '加規則'],
  active: ['active now', '而家生效'],
  waiting: ['waiting', '等緊'],
  remove: ['Remove', '刪除'],
  noRules: ['No schedules yet.', '未有時間表。'],
  ruleInvalid: ['Check the name, times and days.', '檢查吓名稱、時間同日子。'],
  logo: ['Logo', '標誌'],
  logoHelp: [
    'PNG, JPEG, WebP or SVG up to 5 MB. Redrawn to a 128 px PNG in this browser and never uploaded.',
    'PNG、JPEG、WebP 或 SVG，最大 5 MB，會喺瀏覽器轉做 128 px PNG，唔會上載。',
  ],
  uploadLogo: ['Upload logo', '上載標誌'],
  logoFailed: ['That image could not be used.', '呢張圖用唔到。'],
};

export const LANGUAGES = Object.freeze(['en', 'yue', 'bilingual']);

const fill = (text, vars) =>
  text.replace(/%\{(\w+)\}/g, (match, name) => (name in vars ? vars[name] : match));

// Personal wording: an optional translator (the personal vocabulary loader) that may replace
// any entry by key. It is cleared while School mode is on.
let override = null;
export const setWordingOverride = (translate) => {
  override = typeof translate === 'function' ? translate : null;
};

export function t(key, language = 'en', vars = {}) {
  const entry = STRINGS[key];
  if (!entry) return key;
  const [en, yue] = entry
    .map((text, index) => (override ? override(key, index ? 'yue' : 'en', text) : text))
    .map((text) => fill(text, vars));
  if (language === 'yue') return yue;
  if (language === 'bilingual') return en === yue ? en : `${en} · ${yue}`;
  return en;
}

export const hasString = (key) => Object.prototype.hasOwnProperty.call(STRINGS, key);
