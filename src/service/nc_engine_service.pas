unit nc_engine_service;

{$codepage utf8}
{$mode delphiunicode}
{$H+}

interface

uses
    nc_types,
    nc_engine_contract,
    nc_engine_context,
    nc_engine_intf,
    nc_dictionary_sqlite,
    nc_user_dictionary,
    nc_lm_repair_host,
    nc_pinyin_input_diagnostics,
    nc_local_completion_host,
    nc_char_lm, nc_char_lm_host, nc_one_key_rerank_host;

const
    c_engine_error_unknown_context = 1;
    c_engine_error_stale_generation = 2;
    c_engine_error_not_implemented = 3;
    c_engine_error_dictionary_unavailable = 4;
    c_engine_error_dictionary_query = 5;

type
    TncEngineService = class(TncEngineCore)
    private
        FContexts: TncEngineContextRegistry;
        FEngine: TncEngine;
        FInputDiagnostics: TncPinyinInputDiagnostics;
        FStateStore: TncUserDictionary;
        FState: TncEngineState;
        FConfig: TncEngineConfig;
        FLmRepair: IncLongLocalRepair;
        FLocalCompletionHost: TncLocalCompletionHost;
        FCharLm: IncCharLm;
        FOneKeyRerankHost: TncOneKeyRerankHost;
        FLoadedContextId: QWord;
        FDictionaryError: string;
        procedure Initialize(const dictionary_path: string;
            const traditional_dictionary_path: string;
            const user_dictionary_path: string);
        function PrepareContext(const context_id: QWord;
            const generation_id: QWord; out context: TncEngineContext): Cardinal;
        procedure ApplyStateToConfig(const state: TncEngineState;
            var config: TncEngineConfig);
        function PersistentStateChanged(const old_state: TncEngineState;
            const new_state: TncEngineState): Boolean;
        procedure InvalidateLearnedCandidates;
        function SavePersistentState(const state: TncEngineState): Boolean;
        procedure SyncStateFromEngine;
        procedure SetEngineLeftContext(const context: TncEngineContext);
        function ActivateContext(const context: TncEngineContext): Boolean;
        function KeyEventToVirtualKey(const key_event: TncKeyEvent;
            out key_code: Word; out key_state: TncKeyState): Boolean;
        procedure SyncContext(const context: TncEngineContext);
        procedure NormalizeCandidates(var candidates: TncCandidateList;
            const query: string);
        procedure PopulateResult(const context: TncEngineContext;
            var engine_result: TncEngineResult);
        function QueueLongNeuralCompletion(
            const context: TncEngineContext): Boolean;
        function QueueOneKeyRerank(const context: TncEngineContext): Boolean;
        function RemoveCandidate(const context: TncEngineContext;
            const candidate_index: Integer): Boolean;
    public
        constructor Create; overload;
        constructor Create(const dictionary_path: string); overload;
        constructor Create(const dictionary_path: string;
            const user_dictionary_path: string); overload;
        constructor Create(const dictionary_path: string;
            const traditional_dictionary_path: string;
            const user_dictionary_path: string); overload;
        destructor Destroy; override;
        function CreateContext(const context_id: QWord): Boolean; override;
        function DestroyContext(const context_id: QWord): Boolean; override;
        function ResetContext(const context_id: QWord;
            const generation_id: QWord): Boolean; override;
        function SetActive(const context_id: QWord; const active: Boolean;
            const generation_id: QWord): Boolean; override;
        function SetSurrounding(const context_id: QWord; const text: string;
            const cursor_offset: Integer; const generation_id: QWord; const reported: Boolean = True): Boolean;
            override;
        function GetState(out state: TncEngineState): Boolean; override;
        function SetState(const incoming_state: TncEngineState): Boolean; override;
        function ClearUserDictionary: Boolean; override;
        function ImportUserWords(const path: string; out entries, imported: Integer): Boolean; override;
        function ExportUserWords(const path: string; out count: Integer): Boolean; override;
        function ForgetUserWords(const path: string; out count: Integer): Boolean; override;
        function ProcessKey(const context_id: QWord; const generation_id: QWord;
            const key_event: TncKeyEvent): TncEngineResult; override;
        function PollResult(const context_id: QWord;
            const generation_id: QWord): TncEngineResult; override;
        function RemoveCandidateVerified(const context_id, generation_id: QWord;
            const candidate_index: Integer; const expected_query, expected_text,
            expected_comment: string): TncEngineResult; override;
        function CandidateActionVerified(const context_id, generation_id,
            revision: QWord; const page_index, candidate_index: Integer;
            const remove: Boolean; const expected_query, expected_text,
            expected_comment: string): TncEngineResult; override;
        function ContextCount: Integer;
        procedure ClearContexts;
        function DictionaryReady: Boolean;
        function UserDictionaryReady: Boolean;
        function RemoveUserCandidate(const context_id: QWord;
            const generation_id: QWord;
            const candidate_index: Integer): Boolean;
        property DictionaryError: string read FDictionaryError;
    end;

implementation

uses
    nc_custom_phrases, nc_user_word_import, nc_wubi_table,
    SysUtils,
    nc_config,
    nc_platform_compat,
    nc_shortcut;

constructor TncEngineService.Create;
begin
    inherited Create;
    Initialize('', '', '');
end;

constructor TncEngineService.Create(const dictionary_path: string);
begin
    inherited Create;
    Initialize(dictionary_path, get_default_dictionary_path_traditional, '');
end;

constructor TncEngineService.Create(const dictionary_path: string;
    const user_dictionary_path: string);
begin
    inherited Create;
    Initialize(dictionary_path, get_default_dictionary_path_traditional,
        user_dictionary_path);
end;

constructor TncEngineService.Create(const dictionary_path: string;
    const traditional_dictionary_path: string;
    const user_dictionary_path: string);
begin
    inherited Create;
    Initialize(dictionary_path, traditional_dictionary_path,
        user_dictionary_path);
end;

procedure TncEngineService.Initialize(const dictionary_path: string;
    const traditional_dictionary_path: string;
    const user_dictionary_path: string);
var
    provider: TncSqliteDictionary;
    active_dictionary_path: string;
    runtime_directory: string;
    char_lm_host: TncCharLmHost;
begin
    FContexts := TncEngineContextRegistry.Create;
    FEngine := nil;
    FInputDiagnostics := TncPinyinInputDiagnostics.Create;
    FStateStore := nil;
    FLmRepair := nil;
    FLocalCompletionHost := nil;
    FLoadedContextId := c_invalid_context_id;
    FDictionaryError := '';
    nc_initialize_engine_state(FState);

    if user_dictionary_path <> '' then
    begin
        FStateStore := TncUserDictionary.Create(user_dictionary_path);
        if not FStateStore.Open then
        begin
            FDictionaryError := 'user dictionary open failed: ' +
                FStateStore.ErrorMessage;
            FreeAndNil(FStateStore);
        end
        else if not FStateStore.LoadEngineState(FState) then
            FDictionaryError := 'user state load failed: ' +
                FStateStore.ErrorMessage;
    end;

    FConfig := nc_default_engine_config;
    ApplyStateToConfig(FState, FConfig);
    FEngine := TncEngine.Create(FConfig, False, True, False);
    FEngine.configure_dictionary_paths(dictionary_path,
        traditional_dictionary_path, user_dictionary_path);

    if (dictionary_path = '') and (traditional_dictionary_path = '') and
        (user_dictionary_path = '') then
        Exit;

    if FState.dictionary_variant = dv_traditional then
        active_dictionary_path := traditional_dictionary_path
    else
        active_dictionary_path := dictionary_path;

    provider := TncSqliteDictionary.Create(active_dictionary_path,
        user_dictionary_path);
    if not provider.open_for_input(FState.dictionary_variant) then
    begin
        provider.Free;
        if FDictionaryError = '' then
            FDictionaryError := 'unable to open dictionary database';
        Exit;
    end;
    if (active_dictionary_path <> '') and not provider.base_ready then
    begin
        provider.Free;
        if FDictionaryError = '' then
            FDictionaryError := 'unable to open base dictionary: ' +
                active_dictionary_path;
        Exit;
    end;

    FEngine.set_dictionary_provider(provider);
    FEngine.prewarm_dictionary_caches;
    runtime_directory := ExtractFileDir(ParamStr(0));
    FLmRepair := TncLmRepairHost.Create(
        runtime_directory, True);
    FEngine.set_long_local_repair(FLmRepair);
    char_lm_host := TncCharLmHost.Create(runtime_directory, True);
    FCharLm := char_lm_host;
    FEngine.set_char_lm(FCharLm, True, True);
    FLocalCompletionHost := TncLocalCompletionHost.Create;
    FLocalCompletionHost.SetCharLm(char_lm_host.background_view);
    FOneKeyRerankHost := TncOneKeyRerankHost.Create(char_lm_host.background_view);
end;

destructor TncEngineService.Destroy;
begin
    FOneKeyRerankHost.Free;
    FLocalCompletionHost.Free;
    FEngine.Free;
    FInputDiagnostics.Free;
    FLmRepair := nil;
    FCharLm := nil;
    FStateStore.Free;
    FContexts.Free;
    inherited Destroy;
end;

procedure TncEngineService.ApplyStateToConfig(const state: TncEngineState;
    var config: TncEngineConfig);
begin
    config.input_mode := state.input_mode;
    config.dictionary_variant := state.dictionary_variant;
    config.pinyin_input_scheme := state.pinyin_scheme;
    config.wubi_mixed := state.wubi_mixed;
    config.wubi_context_order := state.wubi_context_order;
    config.wubi_auto_commit := state.wubi_auto_commit;
    config.candidate_reading_hint := state.candidate_reading_hint;
    config.tab_memory := state.tab_memory;
    config.emoji_candidates := state.emoji_candidates;
    config.shuangpin_full_pinyin := state.shuangpin_full_pinyin;
    config.fuzzy_pinyin_enabled := state.fuzzy_pinyin_enabled;
    config.fuzzy_pinyin_rules := state.fuzzy_pinyin_rules;
    config.full_width_mode := state.full_width_mode;
    config.punctuation_full_width := state.punctuation_full_width;
    config.decimal_period_after_digit := state.decimal_period_after_digit;
    config.punctuation_ascii_symbols := nc_normalize_punctuation_ascii_symbols(state.punctuation_ascii_symbols);
    config.auto_english := state.auto_english;
    config.custom_phrases := Copy(state.custom_phrases);
    config.candidate_page_size := state.candidate_page_size;
    config.candidate_vertical := state.candidate_vertical;
    config.candidate_expand_on_paging := state.candidate_expand_on_paging and not state.candidate_vertical;
    config.candidate_page_key_scheme :=
        state.candidate_page_key_scheme;
    config.one_key_completion_key := state.one_key_completion_key;
    config.second_third_candidate_keys := state.second_third_candidate_keys;
    config.select_character_keys := nc_resolve_select_character_keys(
        state.select_character_keys, state.candidate_page_key_scheme, config.second_third_candidate_keys);
    config.debug_mode := state.debug_mode;
    config.shortcuts := state.shortcuts;
end;

function TncEngineService.PersistentStateChanged(
    const old_state: TncEngineState;
    const new_state: TncEngineState): Boolean;
begin
    Result :=
        (old_state.dictionary_variant <> new_state.dictionary_variant) or
        (old_state.pinyin_scheme <> new_state.pinyin_scheme) or
        (old_state.wubi_mixed <> new_state.wubi_mixed) or
        (old_state.wubi_context_order <> new_state.wubi_context_order) or
        (old_state.wubi_auto_commit <> new_state.wubi_auto_commit) or
        (old_state.candidate_reading_hint <> new_state.candidate_reading_hint) or
        (old_state.tab_memory <> new_state.tab_memory) or
        (old_state.emoji_candidates <> new_state.emoji_candidates) or
        (old_state.shuangpin_full_pinyin <> new_state.shuangpin_full_pinyin) or
        (old_state.fuzzy_pinyin_enabled <>
        new_state.fuzzy_pinyin_enabled) or
        (old_state.fuzzy_pinyin_rules <> new_state.fuzzy_pinyin_rules) or
        (old_state.full_width_mode <> new_state.full_width_mode) or
        (old_state.punctuation_full_width <>
        new_state.punctuation_full_width) or
        (old_state.decimal_period_after_digit <> new_state.decimal_period_after_digit) or
        (old_state.punctuation_ascii_symbols <> new_state.punctuation_ascii_symbols) or
        (old_state.auto_english <> new_state.auto_english) or
        not nc_custom_phrases_equal(old_state.custom_phrases, new_state.custom_phrases) or
        (old_state.candidate_page_size <>
        new_state.candidate_page_size) or
        (old_state.candidate_vertical <> new_state.candidate_vertical) or
        (old_state.candidate_expand_on_paging <>
        new_state.candidate_expand_on_paging) or
        (old_state.candidate_page_key_scheme <>
        new_state.candidate_page_key_scheme) or
        (old_state.one_key_completion_key <>
        new_state.one_key_completion_key) or
        (old_state.select_character_keys <> new_state.select_character_keys) or
        (old_state.second_third_candidate_keys <>
        new_state.second_third_candidate_keys) or
        (old_state.debug_mode <> new_state.debug_mode) or
        (not nc_shortcut_equal(old_state.shortcuts.input_mode_toggle,
        new_state.shortcuts.input_mode_toggle)) or
        (not nc_shortcut_equal(old_state.shortcuts.punctuation_toggle,
        new_state.shortcuts.punctuation_toggle)) or
        (not nc_shortcut_equal(
        old_state.shortcuts.dictionary_variant_toggle,
        new_state.shortcuts.dictionary_variant_toggle)) or
        (not nc_shortcut_equal(old_state.shortcuts.full_width_toggle,
        new_state.shortcuts.full_width_toggle)) or
        (not nc_shortcut_equal(old_state.shortcuts.open_settings,
        new_state.shortcuts.open_settings));
end;

function TncEngineService.SavePersistentState(
    const state: TncEngineState): Boolean;
begin
    Result := True;
    if FStateStore = nil then
        Exit;
    Result := FStateStore.SaveEngineState(state);
    if not Result then
        FDictionaryError := FStateStore.ErrorMessage;
end;

procedure TncEngineService.SyncStateFromEngine;
var
    next_state: TncEngineState;
    engine_config: TncEngineConfig;
begin
    if FEngine = nil then
        Exit;
    engine_config := FEngine.Config;
    next_state := FState;
    next_state.input_mode := engine_config.input_mode;
    next_state.dictionary_variant := engine_config.dictionary_variant;
    next_state.pinyin_scheme := engine_config.pinyin_input_scheme;
    next_state.wubi_mixed := engine_config.wubi_mixed;
    next_state.wubi_context_order := engine_config.wubi_context_order;
    next_state.wubi_auto_commit := engine_config.wubi_auto_commit;
    next_state.candidate_reading_hint := engine_config.candidate_reading_hint;
    next_state.tab_memory := engine_config.tab_memory;
    next_state.emoji_candidates := engine_config.emoji_candidates;
    next_state.shuangpin_full_pinyin := engine_config.shuangpin_full_pinyin;
    next_state.fuzzy_pinyin_enabled := engine_config.fuzzy_pinyin_enabled;
    next_state.fuzzy_pinyin_rules := engine_config.fuzzy_pinyin_rules;
    next_state.full_width_mode := engine_config.full_width_mode;
    next_state.punctuation_full_width :=
        engine_config.punctuation_full_width;
    next_state.decimal_period_after_digit := engine_config.decimal_period_after_digit;
    next_state.punctuation_ascii_symbols := engine_config.punctuation_ascii_symbols;
    next_state.auto_english := engine_config.auto_english;
    next_state.custom_phrases := Copy(engine_config.custom_phrases);
    next_state.candidate_page_size := engine_config.candidate_page_size;
    next_state.candidate_expand_on_paging := engine_config.candidate_expand_on_paging;
    next_state.candidate_vertical := engine_config.candidate_vertical;
    next_state.candidate_page_key_scheme :=
        engine_config.candidate_page_key_scheme;
    next_state.one_key_completion_key :=
        engine_config.one_key_completion_key;
    next_state.second_third_candidate_keys := engine_config.second_third_candidate_keys;
    next_state.select_character_keys := engine_config.select_character_keys;
    next_state.debug_mode := engine_config.debug_mode;
    next_state.shortcuts := engine_config.shortcuts;
    if PersistentStateChanged(FState, next_state) then
        SavePersistentState(next_state);
    FState := next_state;
    FConfig := engine_config;
end;

function TncEngineService.PrepareContext(const context_id: QWord;
    const generation_id: QWord; out context: TncEngineContext): Cardinal;
begin
    context := FContexts.Find(context_id);
    if context = nil then
        Exit(c_engine_error_unknown_context);
    if not context.AdvanceGeneration(generation_id) then
        Exit(c_engine_error_stale_generation);
    Result := 0;
end;

procedure TncEngineService.SetEngineLeftContext(
    const context: TncEngineContext);
var
    left_context: string;
begin
    if (FEngine = nil) or (context = nil) then
        Exit;
    left_context := Copy(context.SurroundingText, 1,
        context.CursorOffset);
    FEngine.set_external_left_context(left_context,
        IntToHex(context.Id, 16), left_context);
end;

function TncEngineService.KeyEventToVirtualKey(
    const key_event: TncKeyEvent; out key_code: Word;
    out key_state: TncKeyState): Boolean;
var
    value: WideChar;
begin
    key_code := 0;
    key_state.shift_down := km_shift in key_event.modifiers;
    key_state.ctrl_down := km_control in key_event.modifiers;
    key_state.alt_down := km_alt in key_event.modifiers;
    key_state.caps_lock := km_caps_lock in key_event.modifiers;

    if (key_event.special_key >= sk_f1) and
        (key_event.special_key <= sk_f24) then
    begin
        key_code := VK_F1 + Ord(key_event.special_key) - Ord(sk_f1);
        Exit(True);
    end;

    case key_event.special_key of
        sk_backspace: key_code := VK_BACK;
        sk_delete: key_code := VK_DELETE;
        sk_enter: key_code := VK_RETURN;
        sk_escape: key_code := VK_ESCAPE;
        sk_space: key_code := VK_SPACE;
        sk_tab: key_code := VK_TAB;
        sk_left: key_code := VK_LEFT;
        sk_right: key_code := VK_RIGHT;
        sk_up: key_code := VK_UP;
        sk_down: key_code := VK_DOWN;
        sk_home: key_code := VK_HOME;
        sk_end: key_code := VK_END;
        sk_page_up: key_code := VK_PRIOR;
        sk_page_down: key_code := VK_NEXT;
        sk_numpad_multiply: key_code := VK_MULTIPLY;
        sk_numpad_add: key_code := VK_ADD;
        sk_numpad_subtract: key_code := VK_SUBTRACT;
        sk_numpad_decimal: key_code := VK_DECIMAL;
        sk_numpad_divide: key_code := VK_DIVIDE;
        sk_shift: key_code := VK_SHIFT;
        sk_control: key_code := VK_CONTROL;
        sk_alt: key_code := VK_MENU;
        sk_super: key_code := VK_LWIN;
        sk_caps_lock: key_code := VK_CAPITAL;
        sk_panel_symbol:
            if (key_event.modifiers = []) and not key_event.is_release and
                (Length(key_event.text) in [1..16]) then key_code := VK_PACKET;
    end;
    if key_code <> 0 then
        Exit(True);

    if key_event.special_key <> sk_none then
        Exit(False);
    if key_event.text = '' then
    begin
        if km_shift in key_event.modifiers then
            key_code := VK_SHIFT
        else if km_control in key_event.modifiers then
            key_code := VK_CONTROL
        else if km_alt in key_event.modifiers then
            key_code := VK_MENU;
        Exit(key_code <> 0);
    end;
    if Length(key_event.text) <> 1 then
        Exit(False);

    value := key_event.text[1];
    if ((value >= 'a') and (value <= 'z')) then
        key_code := Ord(value) - Ord('a') + Ord('A')
    else if ((value >= 'A') and (value <= 'Z')) or
        ((value >= '0') and (value <= '9')) then
        key_code := Ord(value)
    else
        case value of
            ';', ':': key_code := VK_OEM_1;
            '=', '+': key_code := VK_OEM_PLUS;
            ',', '<': key_code := VK_OEM_COMMA;
            '-', '_': key_code := VK_OEM_MINUS;
            '.', '>': key_code := VK_OEM_PERIOD;
            '/', '?': key_code := VK_OEM_2;
            '`', '~': key_code := VK_OEM_3;
            '[', '{': key_code := VK_OEM_4;
            '\', '|': key_code := VK_OEM_5;
            ']', '}': key_code := VK_OEM_6;
            '''', '"': key_code := VK_OEM_7;
        end;
    Result := key_code <> 0;
end;

function TncEngineService.ActivateContext(
    const context: TncEngineContext): Boolean;
var
    key_event: TncKeyEvent;
    key_state: TncKeyState;
    key_code: Word;
    index: Integer;
begin
    Result := (context <> nil) and (FEngine <> nil);
    if not Result then
        Exit;
    if FLoadedContextId = context.Id then
        Exit(True);

    FEngine.end_document;

    FEngine.Reset;
    SetEngineLeftContext(context);
    key_event := Default(TncKeyEvent);
    for index := 1 to Length(context.Composition) do
    begin
        key_event.text := context.Composition[index];
        key_event.modifiers := [];
        // Rebuild literal addresses as typed when another client temporarily
        // owned the engine. Shifted punctuation has to recover its virtual key.
        if Pos(context.Composition[index], ')!@#$%^&*(') > 0 then
            key_event.text := Chr(Ord('0') + Pos(context.Composition[index], ')!@#$%^&*(') - 1);
        if (Pos(context.Composition[index], ')!@#$%^&*(:+<_>?~{|}"') > 0) or
            CharInSet(context.Composition[index], ['A'..'Z']) then
            key_event.modifiers := [km_shift];
        if (index = 1) and CharInSet(context.Composition[index], ['U','I','V']) and
            not context.QuickInputExplicitEntry then
            key_event.modifiers := [km_caps_lock];
        if (not KeyEventToVirtualKey(key_event, key_code, key_state)) or
            (not FEngine.should_handle_key(key_code, key_state)) or
            (not FEngine.process_key(key_code, key_state)) then
        begin
            FEngine.end_document;
            FEngine.Reset;
            context.ClearComposition;
            Break;
        end;
    end;
    // Only raw offsets can be replayed. Double-pinyin rendering is many-to-one.
    if (context.PreeditCaret >= 0) and (context.PreeditCaret < FEngine.preedit_caret) then
    begin
        key_state := Default(TncKeyState);
        key_state.ctrl_down := True;
        for index := FEngine.preedit_caret downto context.PreeditCaret + 1 do
            if not FEngine.process_key(VK_LEFT, key_state) then Break;
    end;
    FLoadedContextId := context.Id;
    SyncContext(context);
end;


procedure TncEngineService.NormalizeCandidates(var candidates: TncCandidateList;
    const query: string);
var
    index: Integer;
begin
    for index := 0 to High(candidates) do
    begin
        // Older candidate construction paths do not initialize metadata that
        // was appended to TncCandidate later. Keep valid metadata intact and
        // normalize only out-of-range values at the service boundary.
        if Ord(candidates[index].source) > Ord(High(TncCandidateSource)) then
            candidates[index].source := cs_rule;
        if Ord(candidates[index].display_kind) >
            Ord(High(TncCandidateDisplayKind)) then
            candidates[index].display_kind := cdk_default;
        FEngine.resolve_user_candidate(query, candidates[index]);
    end;
end;

procedure TncEngineService.SyncContext(const context: TncEngineContext);
var
    candidates: TncCandidateList;
    completion: TncOneKeyCompletion;
begin
    if (context = nil) or (FEngine = nil) then Exit;
    candidates := FEngine.get_candidates;
    NormalizeCandidates(candidates, FEngine.get_last_lookup_key);
    context.UpdateViewport(FConfig.candidate_expand_on_paging,
        context.Composition <> FEngine.get_composition_text,
        FEngine.get_page_index, FEngine.get_page_count,
        FEngine.candidate_paging_expanded);
    FEngine.set_candidate_paging_expanded(context.Viewport.expanded);
    context.SetComposition(FEngine.get_composition_text);
    context.PreeditCaret := FEngine.preedit_caret;
    context.SetCandidates(candidates);
    context.SetRawInput(FEngine.raw_input_candidate, FEngine.raw_input_selected);
    context.SelectCandidate(FEngine.get_selected_index);
    completion := FEngine.get_one_key_completion;
    context.SetCompletion(completion.full_pinyin, completion.text, completion.source);
    context.LearnedCandidatesInvalid := False;
end;

procedure TncEngineService.PopulateResult(const context: TncEngineContext;
    var engine_result: TncEngineResult);
var
    spans: TncPinyinDiagnosticSpans;
    raw, display_text: string;
    pages: TncCandidatePages;
    index, offset, slot: Integer;
    reading: string;
begin
    if (context = nil) or (FEngine = nil) then
        Exit;
    SyncContext(context);
    engine_result.preedit_text := FEngine.get_preedit_text;
    engine_result.preedit_caret := -1;
    engine_result.preedit_warnings := nil;
    if FEngine.config.input_mode = im_chinese then
    begin
        raw := FEngine.get_composition_text;
        spans := FInputDiagnostics.prepare(raw, FEngine.config.pinyin_input_scheme,
            FEngine.quick_input_active or (FEngine.raw_input_candidate <> '') or
            (FConfig.wubi_mixed and nc_is_wubi_code_text(raw)),
            FConfig.shuangpin_full_pinyin, display_text);
        offset := Length(engine_result.preedit_text) - Length(raw);
        if offset >= 0 then
        begin
            engine_result.preedit_text := Copy(engine_result.preedit_text, 1, offset) + display_text;
            if FEngine.preedit_caret >= 0 then
                engine_result.preedit_caret := offset + FInputDiagnostics.display_caret(FEngine.preedit_caret);
            SetLength(engine_result.preedit_warnings, Length(spans));
            for index := 0 to High(spans) do
            begin
                engine_result.preedit_warnings[index].start_index := offset + spans[index].start_index;
                engine_result.preedit_warnings[index].length := spans[index].length;
                engine_result.preedit_warnings[index].kind := Ord(spans[index].kind);
            end;
        end;
    end;
    engine_result.query_text := FEngine.get_last_lookup_key;
    engine_result.selection_keys := FEngine.candidate_selection_keys;
    engine_result.candidate_vertical := FConfig.candidate_vertical;
    engine_result.raw_input_candidate := FEngine.raw_input_candidate;
    engine_result.raw_input_selected := FEngine.raw_input_selected;
    engine_result.candidates := Copy(context.Candidates, 0,
        Length(context.Candidates));
    engine_result.selected_index := context.SelectedIndex;
    engine_result.page_index := FEngine.get_page_index;
    engine_result.page_count := FEngine.get_page_count;
    SetLength(pages, context.Viewport.row_count);
    for index := 0 to High(pages) do
    begin
        pages[index].page_index := context.Viewport.first_page + index;
        if pages[index].page_index = engine_result.page_index then
            pages[index].candidates := Copy(engine_result.candidates)
        else
        begin
            pages[index].candidates := FEngine.get_candidate_page_snapshot(
                pages[index].page_index);
            NormalizeCandidates(pages[index].candidates, engine_result.query_text);
        end;
    end;
    // The first complete reading on page zero gets the reverse-lookup hint.
    // Other Wubi suggestions already carry their next key in the comment.
    if FConfig.wubi_mixed and (Length(pages) > 0) and (pages[0].page_index = 0) and
        (Length(pages[0].candidates) > 0) then
        with pages[0].candidates[0] do
            if (source <> cs_wubi) and (Trim(comment) = '') then
                engine_result.first_candidate_wubi_code := FEngine.wubi_code_hint(text);
    // Display-only readings must not change the candidate identity or the
    // comment used to verify a later click. Include all expanded rows.
    if FConfig.candidate_reading_hint then
        for index := 0 to High(pages) do
            for slot := 0 to High(pages[index].candidates) do
            begin
                reading := FEngine.candidate_reading_hint(pages[index].candidates[slot]);
                if reading = '' then Continue;
                if Length(pages[index].readings) = 0 then
                    SetLength(pages[index].readings, Length(pages[index].candidates));
                pages[index].readings[slot] := reading;
            end;
    context.PublishCandidatePages(pages);
    engine_result.candidate_pages := pages;
    engine_result.candidate_revision := context.CandidateRevision;
    engine_result.completion_text := context.CompletionText;
    engine_result.completion_source := context.CompletionSource;
    // Snapshot the context on the engine thread with these candidates. Input
    // text is sent for the opt-in debug display only, never to runtime logs.
    engine_result.debug_context_enabled := FEngine.config.debug_mode;
    if engine_result.debug_context_enabled then
        engine_result.debug_context_text := FEngine.get_ranking_left_context(
            engine_result.debug_context_source, engine_result.debug_context_reported);
    if engine_result.debug_context_enabled then
        engine_result.debug_context_reported := context.SurroundingReported
    else
    begin
        engine_result.debug_context_text := '';
        engine_result.debug_context_source := lcs_none;
        engine_result.debug_context_reported := False;
    end;
end;

function TncEngineService.QueueLongNeuralCompletion(
    const context: TncEngineContext): Boolean;
var
    task: TncLocalCompletionTask;
begin
    Result := False;
    if (context = nil) or (FEngine = nil) or
        (FLocalCompletionHost = nil) or (not context.Active) or
        (context.Composition = '') then
        Exit;
    task := Default(TncLocalCompletionTask);
    task.dictionary_variant := FConfig.dictionary_variant;
    if not FEngine.get_long_neural_completion_request(task.request) then
        Exit;
    task.context_id := context.Id;
    task.context_instance_id := context.InstanceId;
    task.generation_id := context.Generation;
    Result := FLocalCompletionHost.Enqueue(task);
end;

function TncEngineService.QueueOneKeyRerank(const context: TncEngineContext): Boolean;
var task: TncOneKeyRerankTask;
begin
    Result := False;
    if (context = nil) or (FEngine = nil) or (FOneKeyRerankHost = nil) or
        not context.Active or (context.Composition = '') then Exit;
    task := Default(TncOneKeyRerankTask);
    task.dictionary_variant := FConfig.dictionary_variant;
    if not FEngine.get_one_key_rerank_request(task.request) then Exit;
    task.context_id := context.Id;
    task.context_instance_id := context.InstanceId;
    task.generation_id := context.Generation;
    Result := FOneKeyRerankHost.Enqueue(task);
end;

function TncEngineService.RemoveCandidate(const context: TncEngineContext;
    const candidate_index: Integer): Boolean;
var
    candidate: TncCandidate;
    preserve_candidate: TncCandidate;
    preserve_index: Integer;
    has_preserve_candidate: Boolean;
    query: string;
begin
    Result := False;
    if (context = nil) or (FEngine = nil) or
        (candidate_index < 0) or
        (candidate_index >= Length(context.Candidates)) then
        Exit;
    candidate := context.Candidates[candidate_index];
    if not candidate.deletable then
        Exit;

    preserve_candidate := Default(TncCandidate);
    preserve_index := context.SelectedIndex;
    if (preserve_index < 0) or
        (preserve_index >= Length(context.Candidates)) then
        preserve_index := 0;
    has_preserve_candidate :=
        (preserve_index >= 0) and
        (preserve_index < Length(context.Candidates)) and
        (preserve_index <> candidate_index) and
        (Trim(context.Candidates[preserve_index].text) <> '') and
        (Trim(context.Candidates[preserve_index].text) <>
        Trim(candidate.text));
    if has_preserve_candidate then
        preserve_candidate := context.Candidates[preserve_index];

    query := FEngine.get_last_lookup_key;
    if query = '' then
        query := context.Composition;
    Result := FEngine.remove_user_candidate(query, candidate.text,
        preserve_candidate, has_preserve_candidate);
    if Result then
        SyncContext(context);
end;

function TncEngineService.CreateContext(const context_id: QWord): Boolean;
begin
    Result := FContexts.Add(context_id);
end;

function TncEngineService.DestroyContext(const context_id: QWord): Boolean;
begin
    if FLoadedContextId = context_id then
    begin
        FEngine.end_document;
        FEngine.Reset;
        FLoadedContextId := c_invalid_context_id;
    end;
    Result := FContexts.Remove(context_id);
end;

function TncEngineService.ResetContext(const context_id: QWord;
    const generation_id: QWord): Boolean;
var
    context: TncEngineContext;
begin
    Result := PrepareContext(context_id, generation_id, context) = 0;
    if not Result then
        Exit;
    context.ClearModifierShortcut;
    context.ClearComposition;
    if FLoadedContextId = context_id then
    begin
        // Framework reset ends the current composition but keeps the same
        // input context alive. Preserve document-local completion evidence;
        // deactivation and context destruction still perform a full reset.
        FEngine.Reset(True);
        SetEngineLeftContext(context);
    end;
end;

function TncEngineService.SetActive(const context_id: QWord;
    const active: Boolean; const generation_id: QWord): Boolean;
var
    context: TncEngineContext;
begin
    Result := PrepareContext(context_id, generation_id, context) = 0;
    if not Result then
        Exit;
    context.Active := active;
    if active then
        Result := ActivateContext(context)
    else
    begin
        context.ClearModifierShortcut;
        context.ClearComposition;
        if FLoadedContextId = context_id then
        begin
            FEngine.end_document;
            FEngine.Reset;
            FLoadedContextId := c_invalid_context_id;
        end;
    end;
end;

function TncEngineService.SetSurrounding(const context_id: QWord;
    const text: string; const cursor_offset: Integer;
    const generation_id: QWord; const reported: Boolean): Boolean;
var
    context: TncEngineContext;
begin
    Result := PrepareContext(context_id, generation_id, context) = 0;
    if not Result then
        Exit;
    context.SetSurrounding(text, cursor_offset, reported);
    if FLoadedContextId = context_id then
        SetEngineLeftContext(context);
end;

function TncEngineService.GetState(out state: TncEngineState): Boolean;
begin
    SyncStateFromEngine;
    state := FState;
    state.custom_phrases := Copy(FState.custom_phrases);
    Result := True;
end;

function TncEngineService.SetState(const incoming_state: TncEngineState): Boolean;
var
    state: TncEngineState;
    action: TncShortcutAction;
    phrase: TncCustomPhrase;
    clear_compositions: Boolean;
    next_config: TncEngineConfig;
    previous_config: TncEngineConfig;
    previous_state: TncEngineState;
    dictionary_changed: Boolean;
begin
    state := incoming_state;
    if state.candidate_vertical then state.candidate_expand_on_paging := False;
    if state.select_character_keys <>
        nc_normalize_select_character_keys(state.select_character_keys) then
        Exit(False);
    if state.second_third_candidate_keys <>
        nc_normalize_second_third_candidate_keys(state.second_third_candidate_keys) then
        Exit(False);
    nc_normalize_input_state(state);
    if Length(state.custom_phrases) > c_custom_phrase_max_count then Exit(False);
    for phrase in state.custom_phrases do
        if (nc_custom_phrase_key(phrase.shortcut) <> phrase.shortcut) or
            (phrase.shortcut = '') or not nc_custom_phrase_text_valid(phrase.text) or
            (phrase.as_candidate and not nc_custom_phrase_candidate_allowed(phrase.text)) then Exit(False);
    if (state.candidate_page_size < c_min_candidate_page_size) or
        (state.candidate_page_size > c_max_candidate_page_size) then
        Exit(False);
    if nc_candidate_page_key_conflicts_with_one_key_completion(
        state.candidate_page_key_scheme, state.one_key_completion_key) or
        (state.shortcuts.signature <> c_nc_shortcut_config_signature) or
        nc_shortcut_config_has_duplicates(state.shortcuts) then
        Exit(False);
    for action := Low(TncShortcutAction) to High(TncShortcutAction) do
        if not nc_shortcut_is_valid(nc_shortcut_for_action(
            state.shortcuts, action)) then
            Exit(False);
    clear_compositions :=
        (state.input_mode <> FState.input_mode) or
        (state.dictionary_variant <> FState.dictionary_variant) or
        (state.pinyin_scheme <> FState.pinyin_scheme) or
        (state.wubi_mixed <> FState.wubi_mixed) or
        (state.wubi_context_order <> FState.wubi_context_order) or
        (state.wubi_auto_commit <> FState.wubi_auto_commit) or
        (state.candidate_reading_hint <> FState.candidate_reading_hint) or
        (state.tab_memory <> FState.tab_memory) or
        (state.emoji_candidates <> FState.emoji_candidates) or
        (state.shuangpin_full_pinyin <> FState.shuangpin_full_pinyin) or
        (state.fuzzy_pinyin_enabled <> FState.fuzzy_pinyin_enabled) or
        (state.fuzzy_pinyin_rules <> FState.fuzzy_pinyin_rules);
    previous_state := FState;
    previous_config := FEngine.Config;
    dictionary_changed := state.dictionary_variant <>
        previous_state.dictionary_variant;
    next_config := FEngine.Config;
    ApplyStateToConfig(state, next_config);
    try
        FEngine.update_config(next_config);
    except
        on exception_value: Exception do
        begin
            FDictionaryError := UnicodeString(exception_value.Message);
            FEngine.update_config(previous_config);
            Exit(False);
        end;
    end;
    if dictionary_changed and not FEngine.dictionary_base_ready then
    begin
        FEngine.update_config(previous_config);
        FDictionaryError := 'requested dictionary variant is unavailable';
        Exit(False);
    end;
    if PersistentStateChanged(previous_state, state) and
        not SavePersistentState(state) then
    begin
        FEngine.update_config(previous_config);
        Exit(False);
    end;
    FConfig := FEngine.Config;
    FState := state;
    FState.custom_phrases := Copy(state.custom_phrases);
    if clear_compositions then
    begin
        FContexts.ClearCompositions;
        FLoadedContextId := c_invalid_context_id;
    end;
    Result := True;
end;

function TncEngineService.ExportUserWords(const path: string; out count: Integer): Boolean;
begin
    count := 0;
    try
        Result := (FEngine <> nil) and FEngine.export_user_words(path, count);
    except
        count := 0; Result := False;
    end;
end;

function TncEngineService.ForgetUserWords(const path: string; out count: Integer): Boolean;
var
    content: string;
    words: TncUserWordImportEntries;
    skipped: Integer;
begin
    count := 0;
    try
        Result := (FEngine <> nil) and nc_read_user_word_import_file(path, content) and
            nc_parse_user_word_import(content, words, skipped) and (skipped = 0) and
            FEngine.forget_user_words(words, count);
    except
        count := 0; Result := False;
    end;
    if Result and (count > 0) then InvalidateLearnedCandidates;
end;

procedure TncEngineService.InvalidateLearnedCandidates;
begin
    FContexts.InvalidateLearnedCandidates;
    FLoadedContextId := c_invalid_context_id;
    FEngine.end_document;
    FEngine.Reset;
end;

function TncEngineService.ImportUserWords(const path: string; out entries, imported: Integer): Boolean;
begin
    entries := 0; imported := 0;
    try
        Result := (FEngine <> nil) and FEngine.import_user_words(path, entries, imported);
    except
        entries := 0; imported := 0; Result := False;
    end;
    if Result and (imported > 0) then InvalidateLearnedCandidates;
end;

function TncEngineService.ClearUserDictionary: Boolean;
begin
    Result := (FEngine <> nil) and FEngine.clear_user_dictionary;
    if not Result then
        Exit;
    FContexts.ClearCompositions;
    FLoadedContextId := c_invalid_context_id;
    FEngine.end_document;
    FEngine.Reset;
end;

function TncEngineService.ProcessKey(const context_id: QWord;
    const generation_id: QWord;
    const key_event: TncKeyEvent): TncEngineResult;
var
    context: TncEngineContext;
    key_code: Word;
    key_state: TncKeyState;
    shortcut_action: TncShortcutAction;
    shortcut_value: TncShortcut;
    shortcut_matched: Boolean;
    normalized_key_code: Word;
    execute_modifier_shortcut: Boolean;
    modifier_release: Boolean;
    next_state: TncEngineState;
    raw_key_state: TncKeyState;
    raw_commit_text: string;
    engine_commit_text: string;
    moving_caret: Boolean;
begin
    nc_initialize_engine_result(Result);
    Result.error_code := PrepareContext(context_id, generation_id, context);
    case Result.error_code of
        c_engine_error_unknown_context:
            Result.error_text := 'Unknown input context';
        c_engine_error_stale_generation:
            Result.error_text := 'Stale input generation';
    end;
    if Result.error_code <> 0 then
        Exit;
    if not KeyEventToVirtualKey(key_event, key_code, key_state) then
    begin
        if not key_event.is_release then
            context.CancelModifierShortcut;
        Exit;
    end;

    normalized_key_code := nc_normalize_shortcut_key_code(key_code);
    modifier_release := False;
    shortcut_matched := False;
    if key_event.is_release then
    begin
        if not context.FinishModifierShortcut(normalized_key_code,
            shortcut_action, execute_modifier_shortcut) then
            Exit;
        if not execute_modifier_shortcut then
            Exit;
        modifier_release := True;
        shortcut_matched := True;
    end
    else
    begin
        if context.ModifierShortcutPending and
            (normalized_key_code <> context.ModifierShortcutKeyCode) then
            context.CancelModifierShortcut;
        if km_super in key_event.modifiers then
            Exit;
        shortcut_matched := nc_find_shortcut_action(FEngine.Config.shortcuts,
            key_code, key_state, shortcut_action);
        if shortcut_matched then
        begin
            shortcut_value := nc_shortcut_for_action(FEngine.Config.shortcuts,
                shortcut_action);
            if nc_shortcut_is_modifier_only(shortcut_value) then
            begin
                if key_event.is_repeat then
                    Exit;
                if not context.ModifierShortcutPending then
                    context.BeginModifierShortcut(shortcut_action,
                        normalized_key_code);
                Exit;
            end;
        end;
    end;

    if shortcut_matched then
    begin
        if key_event.is_repeat then
            Exit;
        if shortcut_action = sa_dictionary_variant_toggle then
        begin
            if FState.wubi_mixed then
            begin
                Result.handled := True;
                if ActivateContext(context) then PopulateResult(context, Result);
                Exit;
            end;
            next_state := FState;
            if next_state.dictionary_variant = dv_traditional then
                next_state.dictionary_variant := dv_simplified
            else
                next_state.dictionary_variant := dv_traditional;
            Result.handled := SetState(next_state);
            if not Result.handled then
            begin
                Result.error_code := c_engine_error_dictionary_unavailable;
                Result.error_text := FDictionaryError;
            end;
            Exit;
        end;
    end;

    if not DictionaryReady then
    begin
        Result.error_code := c_engine_error_dictionary_unavailable;
        Result.error_text := 'Input dictionary is unavailable';
        Exit;
    end;
    if not ActivateContext(context) then
    begin
        Result.error_code := c_engine_error_dictionary_unavailable;
        Result.error_text := 'Input engine is unavailable';
        Exit;
    end;

    if (key_event.special_key = sk_delete) and key_state.ctrl_down and
        (not key_state.alt_down) then
    begin
        if (context.SelectedIndex >= 0) and
            (context.SelectedIndex < Length(context.Candidates)) and
            context.Candidates[context.SelectedIndex].deletable then
        begin
            Result.handled := RemoveCandidate(context, context.SelectedIndex);
            PopulateResult(context, Result);
        end;
        Exit;
    end;

    try
        if (key_event.document_typed_text <> '') and (context.Composition = '') then
            FEngine.note_document_typed_text(key_event.document_typed_text);
        FEngine.set_punctuation_preceding_char(Char(key_event.punctuation_preceding_char));
        raw_commit_text := '';
        // Caps Lock reports a lock-state transition, not a modifier release.
        // Both standalone mode keys preserve the original composition before
        // the engine's mode change resets it (including double-pinyin codes).
        if shortcut_matched and (modifier_release or (key_code = VK_CAPITAL)) and
            (shortcut_action = sa_input_mode_toggle) and
            (FState.input_mode = im_chinese) and
            (context.Composition <> '') then
        begin
            raw_key_state := Default(TncKeyState);
            if FEngine.should_handle_key(VK_RETURN, raw_key_state) and
                FEngine.process_key(VK_RETURN, raw_key_state) then
                FEngine.commit_text(raw_commit_text);
        end;

        if (key_code <> VK_PACKET) and not FEngine.should_handle_key(key_code, key_state) then
        begin
            if raw_commit_text <> '' then
            begin
                Result.handled := True;
                Result.commit_text := raw_commit_text;
                SyncStateFromEngine;
                PopulateResult(context, Result);
            end;
            Exit;
        end;

        if context.Composition = '' then
            context.QuickInputExplicitEntry := key_state.shift_down and
                not key_state.caps_lock and
                ((key_code = Ord('U')) or (key_code = Ord('I')) or (key_code = Ord('V')));
        // The client retains the generation for cursor-only navigation.
        // Preserve an in-flight answer and never enqueue a second request.
        moving_caret := not shortcut_matched and (key_code <> VK_DELETE) and
            FEngine.preedit_key(key_code, key_state);
        if key_event.special_key = sk_panel_symbol then
            Result.handled := FEngine.process_panel_symbol(key_event.text)
        else
            Result.handled := FEngine.process_key(key_code, key_state);
        Result.symbol_panel_requested := Result.handled and FEngine.symbol_panel_requested;
        if Result.handled then
        begin
            engine_commit_text := '';
            FEngine.commit_text(engine_commit_text);
            if raw_commit_text <> '' then
                Result.commit_text := raw_commit_text
            else
                Result.commit_text := engine_commit_text;
        end;
        SyncStateFromEngine;
        PopulateResult(context, Result);
        if not moving_caret then
        begin
            context.OneKeyRerankPending := QueueOneKeyRerank(context);
            context.LongCompletionPending := not context.OneKeyRerankPending and QueueLongNeuralCompletion(context);
        end;
        Result.async_pending := context.LongCompletionPending or context.OneKeyRerankPending;
    except
        on exception_value: Exception do
        begin
            Result.handled := False;
            Result.error_code := c_engine_error_dictionary_query;
            Result.error_text := UnicodeString(exception_value.Message);
            FDictionaryError := UnicodeString(exception_value.Message);
        end;
    end;
end;

function TncEngineService.PollResult(const context_id: QWord;
    const generation_id: QWord): TncEngineResult;
var
    context: TncEngineContext;
    finished: TncLocalCompletionFinished;
    one_key: TncOneKeyRerankFinished;
    delivered: Boolean;
begin
    nc_initialize_engine_result(Result);
    context := FContexts.Find(context_id);
    if (context = nil) or (context.Generation <> generation_id) or
        not context.Active then Exit;
    delivered := False;
    if context.LearnedCandidatesInvalid then
    begin
        if not ActivateContext(context) then Exit;
        delivered := True;
    end;
    if (FLocalCompletionHost <> nil) and
        FLocalCompletionHost.TryPopFinishedFor(context_id, finished) and
        (finished.task.context_instance_id = context.InstanceId) and
        (finished.task.generation_id = generation_id) then
    begin
        context.LongCompletionPending := False;
        if not ActivateContext(context) then Exit;
        if finished.accepted then
            FEngine.apply_long_neural_completion(finished.task.request, finished.completion_result);
        delivered := True;
    end;
    if (FOneKeyRerankHost <> nil) and
        FOneKeyRerankHost.TryPopFinishedFor(context_id, one_key) and
        (one_key.task.context_instance_id = context.InstanceId) and
        (one_key.task.generation_id = generation_id) then
    begin
        context.OneKeyRerankPending := False;
        if not ActivateContext(context) then Exit;
        if one_key.changed and FEngine.apply_one_key_rerank(one_key.task.request, one_key.chosen) then
            SyncContext(context);
        context.LongCompletionPending := QueueLongNeuralCompletion(context);
        delivered := True;
    end;
    if not delivered then Exit;
    Result.handled := True;
    PopulateResult(context, Result);
    Result.async_pending := context.LongCompletionPending or context.OneKeyRerankPending;
end;

function TncEngineService.CandidateActionVerified(const context_id, generation_id,
    revision: QWord; const page_index, candidate_index: Integer;
    const remove: Boolean; const expected_query, expected_text,
    expected_comment: string): TncEngineResult;
var
    context: TncEngineContext;
    page: TncCandidatePage;
    snapshot: TncCandidateList;
    published: Boolean;
    key_event: TncKeyEvent;
begin
    nc_initialize_engine_result(Result);
    Result.error_code := PrepareContext(context_id, generation_id, context);
    if Result.error_code <> 0 then Exit;
    if not context.Active then Exit;
    try
        if not ActivateContext(context) then
        begin
            Result.error_code := c_engine_error_dictionary_unavailable;
            Result.error_text := FDictionaryError;
            Exit;
        end;
        if (candidate_index = -1) and (not remove) and (page_index = 0) and
            (revision <> 0) and (revision = context.CandidateRevision) and
            (FEngine.get_last_lookup_key = expected_query) and
            (expected_text <> '') and (expected_comment = '') and
            (context.RawInputCandidate = expected_text) and
            (FEngine.raw_input_candidate = expected_text) then
        begin
            published := FEngine.get_page_index = 0;
            for page in context.CandidatePages do
                published := published or (page.page_index = 0);
            if published and FEngine.activate_raw_input_candidate then
            begin
                key_event := Default(TncKeyEvent);
                key_event.special_key := sk_space;
                Exit(ProcessKey(context_id, generation_id, key_event));
            end;
        end;
        published := False;
        if (revision <> 0) and (revision = context.CandidateRevision) and
            (FEngine.get_last_lookup_key = expected_query) and
            (candidate_index >= 0) then
            for page in context.CandidatePages do
                if (page.page_index = page_index) and
                    (candidate_index < Length(page.candidates)) then
                    published := (page.candidates[candidate_index].text = expected_text) and
                        (page.candidates[candidate_index].comment = expected_comment) and
                        ((not remove) or page.candidates[candidate_index].deletable);
        snapshot := FEngine.get_candidate_page_snapshot(page_index);
        if published and (candidate_index < Length(snapshot)) and
            (snapshot[candidate_index].text = expected_text) and
            (snapshot[candidate_index].comment = expected_comment) and
            FEngine.activate_candidate_page(page_index, candidate_index) then
        begin
            if remove then
            begin
                SyncContext(context);
                Result.handled := RemoveCandidate(context, candidate_index);
            end
            else
            begin
                key_event := Default(TncKeyEvent);
                key_event.special_key := sk_space;
                Exit(ProcessKey(context_id, generation_id, key_event));
            end;
        end;
        PopulateResult(context, Result);
    except
        on exception_value: Exception do
        begin
            Result.error_code := c_engine_error_dictionary_query;
            Result.error_text := UnicodeString(exception_value.Message);
        end;
    end;
end;

function TncEngineService.RemoveCandidateVerified(const context_id,
    generation_id: QWord; const candidate_index: Integer;
    const expected_query, expected_text, expected_comment: string): TncEngineResult;
var
    context: TncEngineContext;
begin
    nc_initialize_engine_result(Result);
    Result.error_code := PrepareContext(context_id, generation_id, context);
    if Result.error_code <> 0 then
        Exit;
    try
        if not ActivateContext(context) then
        begin
            Result.error_code := c_engine_error_dictionary_unavailable;
            Result.error_text := FDictionaryError;
            Exit;
        end;
        // A menu can outlive an asynchronous refresh or a configuration change.
        // Verify identity against the current list before mutating user data.
        SyncContext(context);
        if (FEngine.get_last_lookup_key = expected_query) and
            (candidate_index >= 0) and
            (candidate_index < Length(context.Candidates)) and
            (context.Candidates[candidate_index].text = expected_text) and
            (context.Candidates[candidate_index].comment = expected_comment) then
            Result.handled := RemoveCandidate(context, candidate_index);
        PopulateResult(context, Result);
    except
        on exception_value: Exception do
        begin
            Result.error_code := c_engine_error_dictionary_query;
            Result.error_text := UnicodeString(exception_value.Message);
        end;
    end;
end;

function TncEngineService.ContextCount: Integer;
begin
    Result := FContexts.Count;
end;

procedure TncEngineService.ClearContexts;
begin
    FContexts.Clear;
    FEngine.end_document;
    FEngine.Reset;
    FLoadedContextId := c_invalid_context_id;
end;

function TncEngineService.DictionaryReady: Boolean;
begin
    Result := (FEngine <> nil) and FEngine.dictionary_base_ready;
end;

function TncEngineService.UserDictionaryReady: Boolean;
begin
    Result := (FEngine <> nil) and FEngine.dictionary_user_ready;
end;

function TncEngineService.RemoveUserCandidate(const context_id: QWord;
    const generation_id: QWord; const candidate_index: Integer): Boolean;
var
    context: TncEngineContext;
begin
    Result := PrepareContext(context_id, generation_id, context) = 0;
    if not Result then
        Exit;
    Result := ActivateContext(context) and
        RemoveCandidate(context, candidate_index);
end;

end.
