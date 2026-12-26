# Changelog

## 2.13.0 (build 15, 2026-12-25)

- **Fuzzy Pinyin keeps the language model on.** Cassotis tries the original spelling first. It can also repair one missing, extra, mistyped or transposed key in a long sentence. Choose a prefix and press Backspace to return to your original keystrokes.
- **More natural phrases.** With `xiahaolema`, the engine now favors the common prefix 下好. Common split readings such as 图案 for `tuan` can move up the list. A new decision tree filters unlikely phrases assembled from three to five syllables.
- **A keyboard-friendly symbol picker.** Type `u` and press Tab. Navigate with the arrow keys and insert repeatedly with Space, Return or a click. Double Pinyin and Wubi use Shift + U. Wubi users can disable automatic four-key commits to finish typing English words such as `bitcoin`.
- **Five illustrated themes.** Preview 新茗, 花信, 月岭, 晴帆 and 鎏金 in Appearance. Artwork fills spare space in the completion row and disappears when space is tight. Switching themes keeps the window the same size. Optional Pinyin hints appear beside rare Wubi characters and fuzzy matches.
- **Automatic English in terminal apps.** Leaving a terminal restores the shared mode. Edit the list or opt into per-app memory in General. Upgrades preserve saved choices.
- **More reliable macOS input.** Pressing Space during a late candidate update no longer reopens the window. Rapid keystrokes stay in order across InputMethodKit callbacks, switching fields protects the next composition, and idle sessions stop polling.
- Settings shows the version below the app name in the sidebar.
- Updated Cassotis Lexicon to v2.13.0. The simplified and traditional base dictionaries each gained 2,642 reading entries.
- The new benchmark cases use standard er spelling in 19 long sentences. See [benchmark results](BENCHMARK.md).

![Qingfan candidate theme](docs/images/macos-qingfan.png)
![Yueling candidate theme](docs/images/macos-yueling.png)

![Symbol picker in the Qingfan theme](docs/images/macos-symbols.png)

## 2.12.0 (build 14, 2026-12-21)

- Type unfamiliar characters by stroke order or by the pronunciation of their parts. Try `uhs` for 十 and `uniuniuniu` for 犇. The new entries in the U menu explain both methods.
- Move within uncommitted Pinyin by syllable with Left and Right, or by letter with Option + Left and Right. Shift + Left and Right select candidates. Double Pinyin can show full syllables while Return still commits the original keys.
- Keep Pinyin, its caret and spelling warnings in the application’s text field. The Tab row remains clear when no completion is available.
- Ignore symbol-only terminal prompts and earlier command output when starting a new line. Text on the current line still provides context.
- Show up to two emoji per page alongside matching words. Disable them in General. Mark a single-line custom phrase of up to four characters as the first candidate to accept it with Space.
- Rank short words by dictionary weight when no preceding text is available. Use up to 64 preceding characters in the current sentence for sentence ranking and correction. Offer an alternate sentence for close corrections and reduce interference between unrelated candidates.
- Keep recent direct input as context in clients that cannot supply surrounding text. Clear this fallback on navigation, paste and undo. Fix rhotic syllable checks and Chinese font name lookup for LXGW WenKai.
- Keep the candidate window visible above Spotlight and position it near the insertion point.
- Hide the delete button when the active dictionary includes a learned word with the same reading. Preserve the user's learning history across upgrades.
- Update both dictionaries and the five auxiliary tables to Cassotis Lexicon v2.12.0.

## 2.11.0 (build 12, 2026-12-04)

- Use up to 128 characters of document context for Tab predictions, including incomplete and extendable syllables. Shift + the completion key accepts the first word. The Keys page can disable learning of recurring continuations. A combination typed only once stays in memory.
- Preserve literal email addresses and URLs in Chinese mode, continue an address at the caret and offer common domain suffixes. Click the current 中/英 indicator in the macOS menu bar to change modes.
- Retrain the short-completion and continuation decision trees. Check short-phrase and continuation readings against the typed Pinyin, prefer common combinations over rare exact words, and offer common split readings on single-syllable pages. Fix duplicate and missing entries on traditional pages.
- Update to Cassotis Lexicon v2.11.0 with 272,328 simplified and 275,085 traditional readings. Add a fifth benchmark measuring keys saved during continuous contextual typing.

- The command-line uninstaller now asks you to remove the enabled input source in Keyboard Settings before moving the app. The graphical installer also explains how to restore a missing input menu entry.

## 2.10.0 (build 11, 2026-11-26)

- Add an optional simplified-Chinese Wubi 86 scheme that also accepts Full Pinyin and initials. Include context-ranked duplicate codes, Wubi word completion, next-key hints and a reverse code on the first complete Pinyin candidate.
- Let paging, second/third candidates and first/last characters use any available punctuation pair. The Keys page shows conflicts and explains changes to punctuation input.
- Update both dictionaries to Cassotis Lexicon v2.10.0. Each gains 539 everyday readings. Ship SUN Haifeng’s BSD-licensed Wubi 86 code table separately and load it on demand.

## 2.9.0 (build 10)

- Preserve learned words, selection counts and recent choices when upgrading the built-in dictionaries or switching between simplified and traditional Chinese.
- Add a vertical candidate list with one word per row and Up/Down navigation.
- Export multi-character learned words and their counts to CSV. Search by text or Pinyin prefix and forget selected readings. Imported counts preserve ordinary learning without triggering recent-choice priority.
- Update the existing local character model with sentence-level distillation from Qwen3.5-9B-Base. Retrain seven boosted-tree models, including a new gate for long-sentence repairs, and protect frequent conversational readings.
- Update to Cassotis Lexicon v2.9.0, with 269,924 simplified and 272,681 traditional readings.
- Match x64 rounding in two Apple silicon character-model operations. Long-sentence Tab predictions have up to 120 ms to arrive while existing candidates stay visible.

## 2.8.0 (build 9, 2026-11-19)

- Add optional `[` / `]` selection of the highlighted candidate's first / last character, without learning that character. Bracket paging takes priority.
- Organize paging, candidate selection and completion on a dedicated Keys page; retain native instant saving.
- Temporarily prioritize a word chosen twice within two hours. Single-character learning expires after the same window, avoiding lasting changes from occasional selections.
- Preserve corpus-supported short phrases, score question endings by their Pinyin reading, and prefer the Chinese acknowledgement for `oo` while preserving deliberate English selection.
- Improve traditional-character ordering, including common forms beyond the initial sixteen candidates.
- Reuse language-model output distributions across keystrokes without adding a model.
- Preserve explicit syllable boundaries in long-sentence search, including those supplied by Double Pinyin; prevent mismatched candidates after the dictionary update.
- Keep direct-digit decimal punctuation working when macOS delays input-activity statistics; verify the caret and preceding digit before using the delayed-statistics fallback.
- Align with Windows and Cassotis Lexicon v2.8.0, including expanded everyday vocabulary and revised frequency and completion tables.

## 2.7.0 (build 8, 2026-11-12)

- Add Zhineng ABC Double Pinyin, bringing the total to seven layouts.
- Enable shared-model short-word, phrase and long-correction paths in Double Pinyin and traditional Chinese; keep Taiwan-written 么 distinct from the question-word form 麼.
- Rank single-character candidates with the preceding context, while protecting learned choices and retaining frequency order without context.
- Run a second joint sentence-correction pass when the first changes the draft. Score phrases ending in 没 as questions and protect everyday phrases from rare completions.
- Insert valid split-first-syllable prefixes without displacing the original reading's first candidate; preserve the exact unconsumed keys after selection.
- Add optional semicolon / single-quote selection of the second / third candidate, with Double Pinyin finals taking priority. Preserve the preference and custom phrases across older and compact state updates.
- Add a candidate-window context menu and an automatically saved option to anchor the window at the composition start, enabled by default.
- Update to Windows and Cassotis Lexicon v2.7.0, including conversation word frequencies, refreshed ranking parameters and new weights for the sole neural model.

## 2.6.0 (build 7, 2026-11-03)

- Improve complete-sentence ranking with six non-overlapping word-frequency features and updated long-choice parameters.
- Jointly weigh Pinyin-constrained corrections and shared language-model scores; compare gated, high-weight homophone word replacements without adding a neural model.
- Use context-specific short-word policies, retaining a clearly stronger runner-up from existing scores while protecting user choices.
- Keep single-character candidates in usage order without context. Do not learn a trailing single character separately after partial selection; continue learning the complete committed phrase.
- Append selectable alternative syllable prefixes after a whole syllable’s own characters, and suppress unlikely split particle phrases when they would lead the page.
- Update to Windows and Cassotis Lexicon v2.6.0, including everyday vocabulary, revised word-frequency counts and separate simplified/traditional reading corrections.
- Reuse the indexed word-frequency query across candidate comparisons and release its statement when the dictionary closes.

## 2.5.0 (build 6, 2026-10-30)

- Use general-text word frequencies and the updated short-word ranking tree, retaining common no-context choices while giving context more room to decide.
- Page through all single-character candidates, including syllables with more than 256 readings; fix repeated candidates across pages and restore 嗯 / 噷 for ng / hm.
- Draft short phrases from attested transition paths and load word-transition scores only for the current query, reducing startup work and memory.
- Add an automatically saved Appearance switch for the existing caret mode bubble. Show both modes when switching to Cassotis, remind of English on field focus, and preserve the hint through focus handoffs and modifier notifications.
- Allow Caps Lock as the optional Chinese/English mode key, committing raw composition before switching. Default Shift behavior is unchanged. The optional Caps Lock binding currently does not distinguish physical short and long presses; see CONFIGURATION.md.
- Update the engine and dictionaries to Windows / Cassotis Lexicon v2.5.0. The sole neural model remains unchanged.
- Size the shared model thread pool from the fastest Apple Silicon core tier, with four to eight workers and a physical/system CPU fallback.

## 2.1.0 (build 5, 2026-10-26)

- Import input frequencies from other input methods in Advanced, using comma/Tab-separated text or Windows statistics exports. Show the format and ranking effects before file selection; support UTF-8, BOM-marked UTF-16 and GBK, and report committed entries without blocking the settings window.
- Preserve a common first choice when a no-context language-model replacement has much weaker general-corpus support; consider unfinished phrases without an assumed final comma.
- Clear long-sentence Tab learning together with other learned preferences, including imported frequencies; keep settings and explicit custom phrases.
- Improve three-to-five-syllable phrases: retain a word whose final syllable is still being typed, consider another valid syllable count, and avoid carrying a generated phrase into the next key as a word prefix.
- Score every new correction against the language model, suppress weak single-character combinations and near-duplicates, and keep secondary phrases close to the first candidate's score.
- Match prefixes against canonical Pinyin readings. Longer words that require untyped syllables remain in Tab completion; a uniquely split dictionary key can provide a word's own polyphonic reading.
- Keep general completions ahead of unsupported specialist words, avoid completions that misread the typed keys, and improve the language-model scoring of Tab continuations.
- Improve traditional Chinese ranking and completion by scoring simplified equivalents while preserving Taiwan traditional forms in candidates, pages, commits and background completions. Handle 著 according to its use as a particle or in words such as 著名.
- Add an automatically saved debug-mode option in Advanced. Show the ranking context and its source in the candidate footer, keeping the latest text visible without resizing the panel; logging remains separately controlled and off by default.
- Update to Cassotis Lexicon v2.4.0, with everyday expressions, reading corrections, Taiwan character forms and exact-only recall for rare specialist catalogue terms. The shared neural model remains unchanged.
- Align the engine with Windows v2.4.0. Keep the model's new queried-character interface compatible with macOS UTF-16, foreground/background scheduling and older runtime fallback.
- Preserve custom phrases exactly in traditional mode, and retain a valid draft when a correction fails Pinyin validation.

## 2.0.0 (build 4, 2026-10-17)

- Add an ordered Custom Phrases settings page with explicit Add and Save Changes actions, exact letter shortcuts, literal multiline Tab commits, duplicate priority, and Windows-compatible JSON import/export. Keep numbered candidates and Space unchanged, and protect phrases from asynchronous prediction and learning cleanup.
- Keep drafts separate from saved custom-phrase rows. Cancelling edits or clearing the form cannot mutate the list; failed writes preserve both the draft and the saved contents.
- Allow large custom-phrase lists time to finish saving without reporting a premature connection error; keep ordinary input deadlines unchanged.
- Move the logging controls into Advanced. Keep per-keystroke IPC small even for the maximum custom-phrase list, and preserve phrases when older clients update settings.

- Add automatically saved ASCII-punctuation exceptions with Markdown, standard Chinese and custom presets. Preserve saved exceptions while disabled by English punctuation or full-width input.
- Recognize English in Chinese full-Pinyin, half-width mode, preserving case and allowing Space, arrow keys and verified mouse selection without changing Chinese candidate numbering. Remember explicit choices without creating English user words.
- Keep original typed keys through typo-corrected partial selection and undo, including swaps across word boundaries (`quanptai`, `jitnian`).
- Restore both nasal-boundary prefixes for input such as `tiana` and `xinga`, retaining the original boundary, complete candidates, all prefix homophones and stable pages; explicit apostrophe and Double Pinyin boundaries remain authoritative.
- Fix `ying`, `jiu` and `bu` to prefer 应/應, 就 and 不 in simplified and traditional Chinese.
- Do not learn a rejected long-sentence completion when the next key only lengthens or rewrites the last syllable (`jid` → `jidu`, `xia` → `xian`); a key that starts a new syllable still records the rejection.
- Read a three- to five-syllable phrase that is no dictionary entry as a clause inside a sentence when nothing precedes it, and prefer the dictionary's most frequent words there (`shezhizhong` → 设置中, no longer 射之中).
- Draft such a phrase from every way its letters read as the same number of syllables and let the language model choose among them (`henganjing` → 很干净, no longer only 恒安静; `nangaode` → 难搞的).
- Do not remember complete Pinyin committed as letters with Return (`zhengquede`) as the input's choice unless the letters spell an English word or the raw-text candidate was selected, and learn only Chinese text as the answer to a one-key completion.
- Continue a whole dictionary line of five characters or more in the completion row with the continuation rows anchored on it, even when the line carries no path of words, instead of one more generated character; with the lexicon's next lines of classical poetry, `chunmianbujuexiao` offers 春眠不觉晓，处处闻啼鸟. The dictionary importer accepts such a continuation (a punctuation mark and up to eleven syllables).
- Align with the Windows and Cassotis Lexicon v2.2.0 releases, including 67 additional reply, set and repository phrases per script on top of the earlier 389 additions.
- Add 7,747 classical poetry lines, complete a line from its first syllables, and suggest the next line after a fully typed verse. Correct polyphonic readings in words and poetry; retain the upstream poetry license.
- Replace all eleven neural graphs with one shared character language model for sentence and word selection, completion, phrase generation and Pinyin-constrained correction; remove the retired graphs, indexes, hosts and compact parameters.
- Improve the first two long-sentence candidates, and make completed long input follow the same candidate path whether entered at once or key by key.
- Generate and correct three-to-five-syllable phrases outside the dictionary; preserve fixed exact and learned preferences, and remember explicitly selected phrases.
- Add U/I/V symbols, dates, times, Chinese numbers and financial amounts, including Shift-entry for double Pinyin and a/b/c/d selection for numeric candidates. See [Quick Input](QUICK_INPUT.md).
- Add the default-on, immediately saved decimal-period-after-digit preference. Direct typing is distinguished from pasted text, candidate selection and cursor movement without HID access. Preserve digits typed while the engine starts so the preference works immediately, without opening Settings; keep an explicitly disabled choice when upgrading.
- Compress the installer DMG with LZMA to reduce the download size while keeping the complete dictionaries and shared model.
- Ignore non-key events delivered to the input method's `handleEvent:`, where reading `keyCode` from a mouse drag raised an exception and broke the input connection.
- Cancel a modifier-only shortcut, such as the bare Shift Chinese/English switch, when a key or mouse button was pressed while the modifier was held, including input the frontmost application consumed before the input method saw it (for example Shift+Return in some terminals). The frontend compares system-wide event counts and times around the press and release; it reads no key contents and needs no privacy permission, and keeps the previous behavior when the counters are unavailable. When events are handled late and the counters cannot show whether input fell inside the hold, the shortcut is cancelled.
- Remember the Chinese/English mode per application. With the default-on "remember per application" preference in Settings → General, each application keeps the mode the user last chose there and restores it when that application becomes active again; an application that was never switched in inherits the current mode, and turning the preference off returns to one global mode. The memory lives in the input method's UserDefaults and survives a restart.

## 1.0.0 (build 3)

- Align the engine, dictionaries and deployed models with Windows / Cassotis Lexicon v1.31.0.
- Replace RBT3 with a shared character language model for long sentences, contextual words, mixed Pinyin abbreviations and Tab continuations. Keep dictionary, pronunciation and learned-preference protections.
- Improve whole-word recall for mixed abbreviations, including single-consonant `n` / `m` / `r` and `zh` / `ch` / `sh` boundaries.
- Compare completion of the current word with following phrases and predicted next characters; base Tab decisions on the final visible candidate and preserve explicit syllable boundaries.
- Rerank short Tab suggestions asynchronously after displaying the lexical choice. Reject results from replaced input generations or recreated contexts.
- Reuse only the model stage of long-completion prefetch, then apply the shared-LM policy to the final request. Follow the upstream 80 ms production result budget.
- Store the character model in verified source parts and reconstruct it atomically during builds; ship only the complete model in the application.

## 0.2.0 (build 2)

- Align the shared engine, production models and dictionaries with Windows / Cassotis Lexicon v1.29.0.
- Add conservative short-word context reranking with shared encoder segments and a 30 ms result budget, preserving learned preferences and safe abstention.
- Improve literary paths, bounded classical phrase recovery, decreasing long-sentence prefixes, fuzzy character ordering and evidence-backed compound candidates.
- Add optional three-row candidate browsing, stable paging and direct mouse selection across visible rows; verified snapshots reject stale selections and removals. Inactive rows reserve the same number-label width as the active row so words stay in place when moving up or down. Keep the completion row visible.
- Add exact specialist vocabulary without polluting general predictions, deduplicate popularity evidence for additive readings, and accelerate Pinyin and dictionary prefix lookup.
- Correct ARM64 compiler differences in score-sentinel comparisons and floating-point intermediates to preserve candidate paths and Delphi scoring semantics.
- Keep automatic input-source enablement requests and per-layer notarization; upgrades preserve settings and learning. Explain the manual System Settings path when macOS does not show a consent dialog, and automatically verify enablement when returning to the installer.


## 0.1.0 (build 1)

- Use the stable lowercase release filename `cassotis-ime-macos-<version>-arm64-installer-signed.dmg` and document signing and notarization separately.
- Style the installer disk image with a website-inspired Retina background and a saved Finder layout for the installer and installation guide.
- Add an automatically saved logging switch, off by default, that starts or stops file logging immediately without restarting the input engine; rotate active logs at 2 MiB.
- Clearly label the DMG, mounted volume and bundled application as the Cassotis installer.
- Use the same white-backed logo with pronounced rounded corners in the macOS input-source switcher, menu bar and Cassotis's Chinese/English status bubble.
- Align the engine and dictionaries with Windows / Cassotis Lexicon v1.27.0; retain macOS 0.1.0 and build 1.
- Validate reused Pinyin paths against current syllable boundaries, restore five-syllable decoding, and bound cold character-LM work and exact-prefix learning bonuses.
- Offer an exact-word Tab join when no prediction is available, without learning the joined text. Show joins in the normal text color and predictive continuations in the theme accent color.
- Preserve attested compound-prefix highlighting on the five-syllable fast path and carry completion sources through the native protocol.
- Follow Windows' predictive-only completion statistics and long-sentence Top1/Top2 scoring.


- Prevent background macOS input clients from interrupting a composition. Finish launching the new frontend during installation so the first key does not wait on executable verification; restore the previous app if launch fails.

- Align the engine and lexicon with Windows / Cassotis Lexicon v1.26.1.
- Add guarded joint sentence repair with a bilateral verifier and preserve exact FP32 evidence when reusing query encodings.
- Reuse validated repaired prefixes for displayed and committed Tab completions; prefetch long completion work with request and context isolation.
- Fix Ziguang initial/final boundaries, including `sh`, `zh`, and `ch` for `song`, `zong`, and `cong`. Keep completed `ng` syllables and mixed retroflex abbreviations stable through typing, backspace and partial selection.
- Display learned words in the active simplified/traditional script while preserving learning identity and removal of both aliases.
- Show conservative invalid-Pinyin and repeated-vowel diagnostics in the candidate footer, preserving the two-row height, Tab completions and logo. Also supply marked-text colors to clients that retain them; macOS can replace inline styles.
- Reduce exact-component sorting work without changing ordering.

### Earlier changes

- Add a native macOS InputMethodKit / AppKit input method with a Free Pascal helper, local ONNX inference and simplified/traditional dictionaries.
- Align the pinyin engine with Windows 1.25.0, using Lexicon 1.25.0 and schema 24; cover prefix recall, compound ranking, ü aliases and stable candidate paging.
- Support full pinyin, abbreviated pinyin, six double-pinyin schemes, fuzzy matching, local learning and Tab completion.
- Keep the candidate panel at two rows, show up to nine candidates, highlight the selected item and allow removal of user words.
- Provide eight appearance options, font completion, live previews, native shortcut recording and automatically saved settings.
- Show an animated Chinese/English status bubble with the color logo and 13-point text at the caret on mode changes and input-source activation; avoid system cursor accessories, dismiss automatically and respect reduced motion.
- Use the color logo in the input menu and link About and Settings to the macOS website.
- Handle Chinese punctuation, cold-start keystrokes, focus changes, secure fields and recovery from helper failures.
- Provide build, rebuild and packaging scripts, plus a native graphical installer that preserves user settings and learning data.
- Keep source distributions focused on runtime and build components, validate assets with standalone checksums, and use configurable compiler and lexicon locations.
