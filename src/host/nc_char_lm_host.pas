unit nc_char_lm_host;

{ Host side of the shared character LM:
  IncCharLm over nc_lm_* in libcassotis_ort.dylib. The model
  lives in <runtime>/char_lm; any load failure
  leaves the model unavailable and every ranking unchanged.

  One session serves the engine thread (long and short rerank, latency
  sensitive) and the Tab continuation worker. Engine calls wait at most
  c_foreground_wait_ms for a running call; worker calls go through
  background_view, wait for the model and step aside while an engine call is
  waiting. }

{$codepage utf8}
{$mode delphiunicode}
{$H+}

interface

uses SysUtils, Classes, SyncObjs, Dynlibs, nc_platform_compat, Generics.Collections, nc_char_lm;

type
    TncCharLmHost = class(TInterfacedObject, IncCharLm, IncCharLmNext, IncCharLmQuery,
        IncCharLmContinue, IncCharLmPlainAndContext)
    private type
        TCreateModel = function(directory: PAnsiChar; intra_threads: Integer;
            error_text: PAnsiChar; capacity: Integer): Pointer; cdecl;
        TScoreTexts = function(handle: Pointer; context: PWideChar; texts: PPWideChar;
            count, min_count, max_nodes: Integer; out_logp: PSingle; timeout_ms: Integer;
            error_text: PAnsiChar; capacity: Integer): Integer; cdecl;
        TScoreTextsNext = function(handle: Pointer; context: PWideChar; texts: PPWideChar;
            count, min_count, max_nodes: Integer; out_logp: PSingle; next_indices: PInteger;
            next_count, top_k: Integer; out_next_code_points: PCardinal; out_next_logp: PSingle;
            timeout_ms: Integer; error_text: PAnsiChar; capacity: Integer): Integer; cdecl;
        TScoreTextsQuery = function(handle: Pointer; context: PWideChar; texts: PPWideChar;
            count, min_count, max_nodes: Integer; out_logp: PSingle; next_indices: PInteger;
            next_count, query_count: Integer; query_code_points: PCardinal;
            out_query_logp: PSingle; timeout_ms: Integer; error_text: PAnsiChar;
            capacity: Integer): Integer; cdecl;
        TScoreTextsPlainAndContext = function(handle: Pointer; context: PWideChar;
            texts: PPWideChar; count: Integer; out_logp: PSingle; timeout_ms: Integer;
            error_text: PAnsiChar; capacity: Integer): Integer; cdecl;
        TContinueText = function(handle: Pointer; context, prefix: PWideChar;
            max_chars: Integer; out_text: PWideChar; out_capacity: Integer; out_logp: PSingle;
            timeout_ms: Integer; error_text: PAnsiChar; capacity: Integer): Integer; cdecl;
        TDestroyModel = procedure(handle: Pointer); cdecl;
    private
        m_directory, m_error: string;
        m_threads, m_timeout_ms: Integer;
        m_loader: TThread;
        m_signal: TEvent;
        m_ready, m_stopping: Integer;
        m_module: TLibHandle;
        m_handle: Pointer;
        m_score: TScoreTexts;
        m_score_next: TScoreTextsNext;
        m_score_query: TScoreTextsQuery;
        m_score_plain_and_context: TScoreTextsPlainAndContext;
        m_continue: TContinueText;
        m_destroy: TDestroyModel;
        m_gate: TCriticalSection;
        m_plain_gate: TCriticalSection;
        m_foreground_waiting: Integer;
        // Fixed ranges and trie attention give each text a bit-identical
        // score in any batch. Share it across overlapping candidate pools.
        m_plain_cache: TDictionary<string, Single>;
        procedure load;
        function enter_foreground: Boolean;
        // Asks for next characters (top_k > 0) or for asked characters
        // (query_count > 0) after next_texts, not both.
        function run_score(const context: string; const texts: TArray<string>;
            const min_count, max_nodes: Integer; const next_texts: TArray<Integer>;
            const top_k: Integer; const query_chars: TArray<string>; const query_count: Integer;
            out logp: TArray<Single>; out next_chars: TArray<string>;
            out next_logp, query_logp: TArray<Single>): Integer;
        function score(const background: Boolean; const context: string;
            const texts: TArray<string>; const min_count, max_nodes: Integer;
            const next_texts: TArray<Integer>; const top_k: Integer;
            const query_chars: TArray<string>; const query_count: Integer;
            out logp: TArray<Single>; out next_chars: TArray<string>;
            out next_logp, query_logp: TArray<Single>): Integer;
        function run_continue(const context, text: string; const max_chars: Integer;
            out chars: TArray<string>; out logp: TArray<Single>): Integer;
    public
        // intra_threads <= 0 uses nc_shared_lm_threads.
        constructor Create(const directory: string; background: Boolean;
            intra_threads: Integer = 0; timeout_ms: Integer = 100);
        destructor Destroy; override;
        function char_lm_ready: Boolean;
        function score_texts(const context: string; const texts: TArray<string>;
            const min_count, max_nodes: Integer; out logp: TArray<Single>): Integer;
        function score_texts_background(const context: string; const texts: TArray<string>;
            const min_count, max_nodes: Integer; out logp: TArray<Single>): Integer;
        function score_texts_next(const context: string; const texts: TArray<string>;
            const min_count, max_nodes: Integer; const next_texts: TArray<Integer>;
            const top_k: Integer; out logp: TArray<Single>; out next_chars: TArray<string>;
            out next_logp: TArray<Single>): Integer;
        function score_texts_next_background(const context: string; const texts: TArray<string>;
            const min_count, max_nodes: Integer; const next_texts: TArray<Integer>;
            const top_k: Integer; out logp: TArray<Single>; out next_chars: TArray<string>;
            out next_logp: TArray<Single>): Integer;
        function score_texts_query(const context: string; const texts: TArray<string>;
            const min_count, max_nodes: Integer; const next_texts: TArray<Integer>;
            const query_chars: TArray<string>; const query_count: Integer;
            out logp: TArray<Single>; out query_logp: TArray<Single>): Integer;
        function score_texts_query_background(const context: string;
            const texts: TArray<string>; const min_count, max_nodes: Integer;
            const next_texts: TArray<Integer>; const query_chars: TArray<string>;
            const query_count: Integer; out logp: TArray<Single>;
            out query_logp: TArray<Single>): Integer;
        function cached_plain_scores(const texts: TArray<string>;
            out logp: TArray<Single>): Boolean;
        function score_texts_plain_and_context(const context: string;
            const texts: TArray<string>; out plain_logp, context_logp: TArray<Single>): Boolean;
        function continue_text(const context, text: string; const max_chars: Integer;
            out chars: TArray<string>; out logp: TArray<Single>): Integer;
        function continue_text_background(const context, text: string;
            const max_chars: Integer; out chars: TArray<string>;
            out logp: TArray<Single>): Integer;
        { The same model for a background worker (see the unit comment). }
        function background_view: IncCharLm;
        property last_error: string read m_error;
    end;

{ ORT intra-op threads for the shared LM session. The repair and shared-LM
  hosts open one model and share its session (created by whichever loads
  first), so both ask for the same count. On Apple Silicon use the fastest
  core tier rather than counting efficiency cores as equally fast workers:
  every operator waits for its pool, and extra workers can increase latency
  while the application and display are busy. If the tier is unavailable,
  retain the physical/system CPU-count fallback. Keep the 4-to-8 thread bounds. }
function nc_shared_lm_threads: Integer;

implementation

uses fpjson, jsonparser, nc_runtime_paths, nc_sha256, nc_io_compat;

// The same hardware policy is used by repair, foreground and background work.
function sysctlbyname(name: PAnsiChar; oldp: Pointer; oldlenp: PSizeUInt;
    newp: Pointer; newlen: SizeUInt): LongInt; cdecl; external 'c';

function query_core_count(const name: PAnsiChar): Integer;
var size: SizeUInt; cores: LongInt;
begin
    cores := 0;
    size := SizeOf(cores);
    if (sysctlbyname(name, @cores, @size, nil, 0) <> 0) or
        (size <> SizeOf(cores)) or (cores < 0) then cores := 0;
    Result := cores;
end;

function nc_shared_lm_threads: Integer;
begin
    Result := query_core_count('hw.perflevel0.physicalcpu');
    if Result <= 0 then
        Result := query_core_count('hw.physicalcpu');
    if Result <= 0 then
        Result := GetCPUCount;
    if Result < 4 then
        Result := 4
    else if Result > 8 then
        Result := 8;
end;

const
    c_foreground_wait_ms = 60;
    // The context-free scores kept, by text; emptied when full.
    c_plain_entries = 65536;

type
    TncCharLmLoader = class(TThread)
    private
        FOwner: TncCharLmHost;
    protected
        procedure Execute; override;
    public
        constructor Create(const owner: TncCharLmHost);
    end;

    TncCharLmBackgroundView = class(TInterfacedObject, IncCharLm, IncCharLmNext, IncCharLmQuery, IncCharLmContinue)
    private
        m_host: TncCharLmHost;
        m_keep: IncCharLm;
    public
        constructor Create(const host: TncCharLmHost);
        function char_lm_ready: Boolean;
        function score_texts(const context: string; const texts: TArray<string>;
            const min_count, max_nodes: Integer; out logp: TArray<Single>): Integer;
        function score_texts_next(const context: string; const texts: TArray<string>;
            const min_count, max_nodes: Integer; const next_texts: TArray<Integer>;
            const top_k: Integer; out logp: TArray<Single>; out next_chars: TArray<string>;
            out next_logp: TArray<Single>): Integer;
        function score_texts_query(const context: string; const texts: TArray<string>;
            const min_count, max_nodes: Integer; const next_texts: TArray<Integer>;
            const query_chars: TArray<string>; const query_count: Integer;
            out logp: TArray<Single>; out query_logp: TArray<Single>): Integer;
        function continue_text(const context, text: string; const max_chars: Integer;
            out chars: TArray<string>; out logp: TArray<Single>): Integer;
    end;

constructor TncCharLmBackgroundView.Create(const host: TncCharLmHost);
begin
    inherited Create;
    m_host := host;
    m_keep := host;
end;

function TncCharLmBackgroundView.char_lm_ready: Boolean;
begin
    Result := m_host.char_lm_ready;
end;

function TncCharLmBackgroundView.score_texts(const context: string; const texts: TArray<string>;
    const min_count, max_nodes: Integer; out logp: TArray<Single>): Integer;
begin
    Result := m_host.score_texts_background(context, texts, min_count, max_nodes, logp);
end;

function TncCharLmBackgroundView.score_texts_next(const context: string;
    const texts: TArray<string>; const min_count, max_nodes: Integer;
    const next_texts: TArray<Integer>; const top_k: Integer; out logp: TArray<Single>;
    out next_chars: TArray<string>; out next_logp: TArray<Single>): Integer;
begin
    Result := m_host.score_texts_next_background(context, texts, min_count, max_nodes,
        next_texts, top_k, logp, next_chars, next_logp);
end;

function TncCharLmBackgroundView.score_texts_query(const context: string;
    const texts: TArray<string>; const min_count, max_nodes: Integer;
    const next_texts: TArray<Integer>; const query_chars: TArray<string>;
    const query_count: Integer; out logp: TArray<Single>; out query_logp: TArray<Single>): Integer;
begin
    Result := m_host.score_texts_query_background(context, texts, min_count, max_nodes,
        next_texts, query_chars, query_count, logp, query_logp);
end;

function TncCharLmBackgroundView.continue_text(const context, text: string;
    const max_chars: Integer; out chars: TArray<string>; out logp: TArray<Single>): Integer;
begin
    Result := m_host.continue_text_background(context, text, max_chars, chars, logp);
end;

procedure log_model_state(const message_text: string);
begin
    if GetEnvironmentVariable('CASSOTIS_CHAR_LM_PROFILE') = '1' then
        WriteLn(StdErr, UTF8Encode('[INFO] char-lm ' + message_text));
end;

constructor TncCharLmLoader.Create(const owner: TncCharLmHost);
begin
    inherited Create(True);
    FOwner := owner;
end;

procedure TncCharLmLoader.Execute;
begin
    FOwner.m_signal.WaitFor(High(Cardinal));
    if InterlockedCompareExchange(FOwner.m_stopping, 0, 0) = 0 then FOwner.load;
end;

function TncCharLmHost.enter_foreground: Boolean;
var started: QWord;
begin
    started := nc_monotonic_tick_ms;
    repeat
        if m_gate.TryEnter then Exit(True);
        Sleep(1);
    until nc_monotonic_tick_ms - started >= c_foreground_wait_ms;
    Result := False;
end;

function code_point_text(const cp: Cardinal): string;
begin
    if cp > $10FFFF then Exit('');
    if (cp >= $D800) and (cp <= $DFFF) then Exit('');
    if cp < $10000 then Result := WideChar(cp)
    else Result := UnicodeString(WideChar($D800 + ((cp - $10000) shr 10))) +
        WideChar($DC00 + ((cp - $10000) and $3FF));
end;

function code_point_value(const text: string): Cardinal;
var first, last: Cardinal;
begin
    Result := 0;
    if text = '' then Exit;
    first := Ord(text[1]);
    if (Length(text) = 1) and ((first < $D800) or (first > $DFFF)) then
        Exit(first);
    if Length(text) <> 2 then Exit;
    last := Ord(text[2]);
    if (first >= $D800) and (first <= $DBFF) and
        (last >= $DC00) and (last <= $DFFF) then
        Result := $10000 + ((first - $D800) shl 10) + last - $DC00;
end;

constructor TncCharLmHost.Create(const directory: string; background: Boolean;
    intra_threads: Integer; timeout_ms: Integer);
begin
    inherited Create;
    m_directory := ExpandFileName(nc_model_directory(directory));
    m_threads := intra_threads;
    if m_threads <= 0 then
        m_threads := nc_shared_lm_threads;
    m_timeout_ms := timeout_ms;
    m_gate := TCriticalSection.Create;
    m_plain_gate := TCriticalSection.Create;
    m_plain_cache := TDictionary<string, Single>.Create;
    m_signal := TEvent.Create(nil, True, False, '');
    if background then
    begin
        // Load on first use so dictionary and long-model cold start come first.
        m_loader := TncCharLmLoader.Create(Self);
        m_loader.FreeOnTerminate := False;
        m_loader.Priority := tpLower;
        m_loader.Start;
    end
    else
        load;
end;

destructor TncCharLmHost.Destroy;
begin
    InterlockedExchange(m_stopping, 1);
    if m_signal <> nil then m_signal.SetEvent;
    if m_loader <> nil then begin m_loader.WaitFor; m_loader.Free; end;
    if Assigned(m_destroy) and (m_handle <> nil) then m_destroy(m_handle);
    if m_module <> 0 then UnloadLibrary(m_module);
    m_signal.Free;
    m_gate.Free;
    m_plain_cache.Free;
    m_plain_gate.Free;
    inherited;
end;

function can_cache_plain_scores(const texts: TArray<string>): Boolean;
var
    text: string;
    nodes: Integer;
begin
    // Conservative upper bound on the native trie's size including BOS.
    // Never turn an oversized request into a successful partial cache hit.
    Result := False;
    if (Length(texts) = 0) or (Length(texts) > 256) then Exit;
    nodes := 1;
    for text in texts do
    begin
        if (text = '') or (Length(text) > 1024 - nodes) then Exit;
        Inc(nodes, Length(text));
    end;
    Result := True;
end;

procedure TncCharLmHost.load;
const
    required_files: array[0..1] of string = ('char_lm.onnx', 'char_lm_vocab.bin');
var
    root, hash_value: TJSONData;
    manifest, files: TJSONObject;
    folder, name, path: string;
    folder_utf8: UTF8String;
    create_model: TCreateModel;
    error_text: array[0..1023] of AnsiChar;
begin
    root := nil;
    try
        folder := IncludeTrailingPathDelimiter(m_directory) + 'char_lm';
        root := GetJSON(UTF8Encode(TncFile.ReadAllText(IncludeTrailingPathDelimiter(folder) +
            'runtime_manifest.json', TEncoding.UTF8)));
        if not (root is TJSONObject) then
            raise EInvalidOp.Create('Invalid character LM manifest');
        manifest := TJSONObject(root);
        if manifest.Get('format', 0) <> 1 then
            raise EInvalidOp.Create('Unsupported character LM manifest');
        if not (manifest.Find('files') is TJSONObject) then
            raise EInvalidOp.Create('Incomplete character LM manifest');
        files := TJSONObject(manifest.Find('files'));
        if files.Count < Length(required_files) then
            raise EInvalidOp.Create('Incomplete character LM manifest');
        for name in required_files do
        begin
            hash_value := files.Find(UTF8Encode(name));
            if (hash_value = nil) or (hash_value.JSONType <> jtString) then
                raise EInvalidOp.Create('Missing character LM asset hash');
            path := IncludeTrailingPathDelimiter(folder) + name;
            if not SameText(nc_sha256_file(path), UTF8Decode(hash_value.AsString)) then
                raise EInvalidOp.Create('Character LM asset hash mismatch');
        end;
        m_module := LoadLibrary(UTF8Encode(nc_runtime_library(ExtractFileDir(ParamStr(0)))));
        if m_module = 0 then
            raise EInvalidOp.Create('Character LM runtime unavailable: ' + GetLoadErrorStr);
        create_model := TCreateModel(GetProcedureAddress(m_module, 'nc_lm_create'));
        m_score := TScoreTexts(GetProcedureAddress(m_module, 'nc_lm_score'));
        m_score_next := TScoreTextsNext(GetProcedureAddress(m_module, 'nc_lm_score_next'));
        m_destroy := TDestroyModel(GetProcedureAddress(m_module, 'nc_lm_destroy'));
        m_continue := TContinueText(GetProcedureAddress(m_module, 'nc_lm_continue'));
        m_score_query := TScoreTextsQuery(GetProcedureAddress(m_module, 'nc_lm_score_next_query'));
        m_score_plain_and_context := TScoreTextsPlainAndContext(GetProcedureAddress(m_module, 'nc_lm_score_split'));
        if not Assigned(create_model) or not Assigned(m_score) or not Assigned(m_destroy) then
            raise EInvalidOp.Create('Character LM runtime must be rebuilt');
        folder_utf8 := UTF8Encode(folder);
        FillChar(error_text, SizeOf(error_text), 0);
        m_handle := create_model(PAnsiChar(folder_utf8), m_threads, @error_text[0], Length(error_text));
        if m_handle = nil then
            raise EInvalidOp.Create(UTF8Decode(UTF8String(PAnsiChar(@error_text[0]))));
        InterlockedExchange(m_ready, 1);
        log_model_state(Format('ready; threads=%d; deadline_ms=%d', [m_threads, m_timeout_ms]));
    except
        on E: Exception do
        begin
            m_error := E.Message;
            log_model_state('unavailable; keeping baseline: ' + m_error);
        end;
    end;
    root.Free;
end;

function TncCharLmHost.char_lm_ready: Boolean;
begin
    Result := InterlockedCompareExchange(m_ready, 0, 0) = 1;
    if not Result then m_signal.SetEvent;
end;

function TncCharLmHost.score_texts(const context: string; const texts: TArray<string>;
    const min_count, max_nodes: Integer; out logp: TArray<Single>): Integer;
var
    next_chars: TArray<string>;
    next_logp: TArray<Single>;
begin
    Result := score_texts_next(context, texts, min_count, max_nodes, nil, 0, logp,
        next_chars, next_logp);
end;

function TncCharLmHost.score_texts_background(const context: string; const texts: TArray<string>;
    const min_count, max_nodes: Integer; out logp: TArray<Single>): Integer;
var
    next_chars: TArray<string>;
    next_logp: TArray<Single>;
begin
    Result := score_texts_next_background(context, texts, min_count, max_nodes, nil, 0, logp,
        next_chars, next_logp);
end;

function TncCharLmHost.score(const background: Boolean; const context: string;
    const texts: TArray<string>; const min_count, max_nodes: Integer;
    const next_texts: TArray<Integer>; const top_k: Integer;
    const query_chars: TArray<string>; const query_count: Integer;
    out logp: TArray<Single>; out next_chars: TArray<string>;
    out next_logp, query_logp: TArray<Single>): Integer;
var
    missing: TArray<string>;
    slots: TArray<Integer>;
    scores, added: TArray<Single>;
    at, n: Integer;
    cacheable: Boolean;
begin
    Result := -1;
    SetLength(logp, 0);
    SetLength(next_chars, 0);
    SetLength(next_logp, 0);
    SetLength(query_logp, 0);
    if not char_lm_ready then Exit;
    n := 0;
    cacheable := (context = '') and (Length(next_texts) = 0) and (query_count = 0) and
        (min_count = Length(texts)) and can_cache_plain_scores(texts);
    if cacheable then
    begin
        SetLength(scores, Length(texts));
        m_plain_gate.Acquire;
        try
            for at := 0 to High(texts) do
                if not m_plain_cache.TryGetValue(texts[at], scores[at]) then
                begin
                    if n = 0 then
                    begin
                        SetLength(missing, Length(texts));
                        SetLength(slots, Length(texts));
                    end;
                    missing[n] := texts[at];
                    slots[n] := at;
                    Inc(n);
                end;
        finally
            m_plain_gate.Release;
        end;
        if n = 0 then
        begin
            logp := scores;
            Exit(Length(texts));
        end;
        SetLength(missing, n);
    end;
    if background then
    begin
        while InterlockedCompareExchange(m_foreground_waiting, 0, 0) > 0 do
            Sleep(1);
        m_gate.Acquire;
    end
    else
    begin
        InterlockedIncrement(m_foreground_waiting);
        try
            if not enter_foreground then Exit;
        finally
            InterlockedDecrement(m_foreground_waiting);
        end;
    end;
    try
        if not cacheable then
            Exit(run_score(context, texts, min_count, max_nodes, next_texts, top_k,
                query_chars, query_count, logp, next_chars, next_logp, query_logp));
        if run_score('', missing, n, max_nodes, nil, 0, nil, 0, added,
            next_chars, next_logp, query_logp) <> n then Exit;
        m_plain_gate.Acquire;
        try
            if m_plain_cache.Count + n > c_plain_entries then
                m_plain_cache.Clear;
            for at := 0 to n - 1 do
            begin
                scores[slots[at]] := added[at];
                m_plain_cache.AddOrSetValue(missing[at], added[at]);
            end;
        finally
            m_plain_gate.Release;
        end;
        logp := scores;
        Result := Length(texts);
    finally
        m_gate.Release;
    end;
end;

function TncCharLmHost.score_texts_next(const context: string; const texts: TArray<string>;
    const min_count, max_nodes: Integer; const next_texts: TArray<Integer>;
    const top_k: Integer; out logp: TArray<Single>; out next_chars: TArray<string>;
    out next_logp: TArray<Single>): Integer;
var
    query_logp: TArray<Single>;
begin
    Result := score(False, context, texts, min_count, max_nodes, next_texts, top_k, nil, 0,
        logp, next_chars, next_logp, query_logp);
end;

function TncCharLmHost.score_texts_next_background(const context: string;
    const texts: TArray<string>; const min_count, max_nodes: Integer;
    const next_texts: TArray<Integer>; const top_k: Integer; out logp: TArray<Single>;
    out next_chars: TArray<string>; out next_logp: TArray<Single>): Integer;
var
    query_logp: TArray<Single>;
begin
    Result := score(True, context, texts, min_count, max_nodes, next_texts, top_k, nil, 0,
        logp, next_chars, next_logp, query_logp);
end;

function TncCharLmHost.score_texts_query(const context: string; const texts: TArray<string>;
    const min_count, max_nodes: Integer; const next_texts: TArray<Integer>;
    const query_chars: TArray<string>; const query_count: Integer;
    out logp: TArray<Single>; out query_logp: TArray<Single>): Integer;
var
    next_chars: TArray<string>;
    next_logp: TArray<Single>;
begin
    Result := score(False, context, texts, min_count, max_nodes, next_texts, 0, query_chars,
        query_count, logp, next_chars, next_logp, query_logp);
end;

function TncCharLmHost.score_texts_query_background(const context: string;
    const texts: TArray<string>; const min_count, max_nodes: Integer;
    const next_texts: TArray<Integer>; const query_chars: TArray<string>;
    const query_count: Integer; out logp: TArray<Single>; out query_logp: TArray<Single>): Integer;
var
    next_chars: TArray<string>;
    next_logp: TArray<Single>;
begin
    Result := score(True, context, texts, min_count, max_nodes, next_texts, 0, query_chars,
        query_count, logp, next_chars, next_logp, query_logp);
end;

function TncCharLmHost.cached_plain_scores(const texts: TArray<string>;
    out logp: TArray<Single>): Boolean;
var
    at: Integer;
begin
    Result := False;
    SetLength(logp, 0);
    if not char_lm_ready or not can_cache_plain_scores(texts) then Exit;
    SetLength(logp, Length(texts));
    m_plain_gate.Acquire;
    try
        for at := 0 to High(texts) do
            if not m_plain_cache.TryGetValue(texts[at], logp[at]) then
            begin
                SetLength(logp, 0);
                Exit;
            end;
    finally
        m_plain_gate.Release;
    end;
    Result := True;
end;

function TncCharLmHost.score_texts_plain_and_context(const context: string;
    const texts: TArray<string>; out plain_logp, context_logp: TArray<Single>): Boolean;
var
    pointers: TArray<PWideChar>;
    both: TArray<Single>;
    idx, count, missing: Integer;
    error_text: array[0..1023] of AnsiChar;
    known: Single;
begin
    Result := False;
    SetLength(plain_logp, 0);
    SetLength(context_logp, 0);
    count := Length(texts);
    if not char_lm_ready or not Assigned(m_score_plain_and_context) or (context = '') or
        (count = 0) or (2 * count > 256) or (Pos(#0, context) > 0) then Exit;
    SetLength(pointers, count);
    for idx := 0 to count - 1 do
    begin
        if (texts[idx] = '') or (Pos(#0, texts[idx]) > 0) then Exit;
        pointers[idx] := PWideChar(texts[idx]);
    end;
    SetLength(both, 2 * count);
    InterlockedIncrement(m_foreground_waiting);
    try
        if not enter_foreground then Exit;
    finally
        InterlockedDecrement(m_foreground_waiting);
    end;
    try
        if m_score_plain_and_context(m_handle, PWideChar(context), @pointers[0], count, @both[0],
            m_timeout_ms, @error_text[0], Length(error_text)) <> count then Exit;
    finally
        m_gate.Release;
    end;
    plain_logp := Copy(both, 0, count);
    context_logp := Copy(both, count, count);
    // Kept as the context-free call keeps them (score).
    if can_cache_plain_scores(texts) then
    begin
        m_plain_gate.Acquire;
        try
            missing := 0;
            for idx := 0 to count - 1 do
                if not m_plain_cache.TryGetValue(texts[idx], known) then
                    Inc(missing);
            if m_plain_cache.Count + missing > c_plain_entries then
                m_plain_cache.Clear;
            for idx := 0 to count - 1 do
                m_plain_cache.AddOrSetValue(texts[idx], plain_logp[idx]);
        finally
            m_plain_gate.Release;
        end;
    end;
    Result := True;
end;

function TncCharLmHost.background_view: IncCharLm;
begin
    Result := TncCharLmBackgroundView.Create(Self);
end;

function TncCharLmHost.run_score(const context: string; const texts: TArray<string>;
    const min_count, max_nodes: Integer; const next_texts: TArray<Integer>;
    const top_k: Integer; const query_chars: TArray<string>; const query_count: Integer;
    out logp: TArray<Single>; out next_chars: TArray<string>;
    out next_logp, query_logp: TArray<Single>): Integer;
var
    pointers: TArray<PWideChar>;
    code_points: TArray<Cardinal>;
    idx: Integer;
    error_text: array[0..1023] of AnsiChar;
begin
    Result := -1;
    SetLength(logp, 0);
    SetLength(next_chars, 0);
    SetLength(next_logp, 0);
    SetLength(query_logp, 0);
    if (Length(texts) = 0) or (min_count < 1) or (min_count > Length(texts)) then Exit;
    if (Length(next_texts) > Length(texts)) or (query_count < 0) then Exit;
    if query_count > 0 then
    begin
        if (top_k > 0) or (query_count > 64) or (Length(next_texts) = 0) or
            (Length(query_chars) <> Length(next_texts) * query_count) then Exit;
    end
    else if (Length(next_texts) > 0) and ((top_k < 1) or (top_k > 32)) then Exit;
    // The native ABI uses terminated UTF-16 strings; never silently truncate.
    if Pos(#0, context) > 0 then Exit;
    SetLength(pointers, Length(texts));
    for idx := 0 to High(texts) do
    begin
        if (texts[idx] = '') or (Pos(#0, texts[idx]) > 0) then Exit;
        pointers[idx] := PWideChar(texts[idx]);
    end;
    SetLength(logp, Length(texts));
    if (query_count > 0) and not Assigned(m_score_query) then
    begin
        // An older runtime scores without them: no answer for any.
        SetLength(query_logp, Length(query_chars));
        for idx := 0 to High(query_logp) do
            query_logp[idx] := c_char_lm_no_logp;
        Result := m_score(m_handle, PWideChar(context), @pointers[0], Length(texts),
            min_count, max_nodes, @logp[0], m_timeout_ms, @error_text[0], Length(error_text));
    end
    else if query_count > 0 then
    begin
        SetLength(code_points, Length(query_chars));
        for idx := 0 to High(query_chars) do
            if query_chars[idx] <> '' then
                code_points[idx] := code_point_value(query_chars[idx]);
        SetLength(query_logp, Length(query_chars));
        Result := m_score_query(m_handle, PWideChar(context), @pointers[0], Length(texts),
            min_count, max_nodes, @logp[0], @next_texts[0], Length(next_texts), query_count,
            @code_points[0], @query_logp[0], m_timeout_ms, @error_text[0], Length(error_text));
    end
    else
    begin
        SetLength(next_chars, Length(next_texts) * top_k);
        SetLength(next_logp, Length(next_texts) * top_k);
        if (Length(next_texts) > 0) and Assigned(m_score_next) then
        begin
            SetLength(code_points, Length(next_texts) * top_k);
            Result := m_score_next(m_handle, PWideChar(context), @pointers[0], Length(texts),
                min_count, max_nodes, @logp[0], @next_texts[0], Length(next_texts), top_k,
                @code_points[0], @next_logp[0], m_timeout_ms, @error_text[0], Length(error_text));
            for idx := 0 to High(code_points) do
                if code_points[idx] <> 0 then
                    next_chars[idx] := code_point_text(code_points[idx]);
        end
        else
            Result := m_score(m_handle, PWideChar(context), @pointers[0], Length(texts),
                min_count, max_nodes, @logp[0], m_timeout_ms, @error_text[0], Length(error_text));
    end;
    if Result < min_count then
    begin
        Result := -1;
        SetLength(logp, 0);
        SetLength(next_chars, 0);
        SetLength(next_logp, 0);
        SetLength(query_logp, 0);
    end
    else
        SetLength(logp, Result);
end;

function TncCharLmHost.run_continue(const context, text: string; const max_chars: Integer;
    out chars: TArray<string>; out logp: TArray<Single>): Integer;
var
    buffer: TArray<WideChar>;
    error_text: array[0..1023] of AnsiChar;
    value: string;
    produced, idx, position: Integer;
begin
    Result := -1;
    SetLength(chars, 0);
    SetLength(logp, 0);
    if (not Assigned(m_continue)) or (text = '') or (max_chars < 1) or (max_chars > 32) or
        (Pos(#0, context) > 0) or (Pos(#0, text) > 0) then Exit;
    SetLength(buffer, 2 * max_chars + 1);
    SetLength(logp, max_chars);
    produced := m_continue(m_handle, PWideChar(context), PWideChar(text), max_chars,
        @buffer[0], Length(buffer), @logp[0], m_timeout_ms, @error_text[0], Length(error_text));
    if produced < 0 then
    begin
        SetLength(logp, 0);
        Exit;
    end;
    // One element per character; a supplementary character is a surrogate pair.
    value := PWideChar(@buffer[0]);
    position := 1;
    for idx := 0 to produced - 1 do
    begin
        if position > Length(value) then Break;
        if (position < Length(value)) and ((Ord(value[position]) >= $D800) and (Ord(value[position]) <= $DBFF)) then
        begin
            chars := chars + [Copy(value, position, 2)];
            Inc(position, 2);
        end
        else
        begin
            chars := chars + [string(value[position])];
            Inc(position);
        end;
    end;
    SetLength(logp, Length(chars));
    Result := Length(chars);
end;

function TncCharLmHost.continue_text(const context, text: string; const max_chars: Integer;
    out chars: TArray<string>; out logp: TArray<Single>): Integer;
begin
    Result := -1;
    SetLength(chars, 0);
    SetLength(logp, 0);
    if not char_lm_ready then Exit;
    InterlockedIncrement(m_foreground_waiting);
    try
        if not enter_foreground then Exit;
    finally
        InterlockedDecrement(m_foreground_waiting);
    end;
    try
        Result := run_continue(context, text, max_chars, chars, logp);
    finally
        m_gate.Release;
    end;
end;

function TncCharLmHost.continue_text_background(const context, text: string;
    const max_chars: Integer; out chars: TArray<string>; out logp: TArray<Single>): Integer;
begin
    Result := -1;
    SetLength(chars, 0);
    SetLength(logp, 0);
    if not char_lm_ready then Exit;
    while InterlockedCompareExchange(m_foreground_waiting, 0, 0) > 0 do
        Sleep(1);
    m_gate.Acquire;
    try
        Result := run_continue(context, text, max_chars, chars, logp);
    finally
        m_gate.Release;
    end;
end;

end.
