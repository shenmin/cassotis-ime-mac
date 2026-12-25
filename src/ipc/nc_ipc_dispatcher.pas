unit nc_ipc_dispatcher;

{$codepage utf8}
{$mode delphiunicode}
{$H+}

interface

uses
    nc_engine_contract,
    nc_ipc_protocol;

const
    c_ipc_dispatch_error_invalid_request = 1001;
    c_ipc_dispatch_error_invalid_payload = 1002;
    c_ipc_dispatch_error_operation_failed = 1003;
    c_ipc_dispatch_error_unsupported = 1004;

type
    TncIpcDispatcher = class
    private
        FEngine: TncEngineCore;
        FShutdownRequested: Boolean;
        procedure InitializeResponse(const request: TncIpcEnvelope;
            out response: TncIpcEnvelope);
        procedure SetErrorResponse(const request: TncIpcEnvelope;
            out response: TncIpcEnvelope; const error_code: Cardinal;
            const error_message: string);
        function RequireEmptyPayload(const request: TncIpcEnvelope;
            out response: TncIpcEnvelope): Boolean;
    public
        constructor Create(const engine: TncEngineCore);
        procedure DispatchRequest(const request: TncIpcEnvelope;
            out response: TncIpcEnvelope);
        property ShutdownRequested: Boolean read FShutdownRequested;
    end;

implementation

uses
    SysUtils,
    nc_types,
    nc_ipc_payload;

constructor TncIpcDispatcher.Create(const engine: TncEngineCore);
begin
    inherited Create;
    if engine = nil then
        raise EArgumentNilException.Create('engine');
    FEngine := engine;
    FShutdownRequested := False;
end;

procedure TncIpcDispatcher.InitializeResponse(const request: TncIpcEnvelope;
    out response: TncIpcEnvelope);
begin
    response.message_type := request.message_type;
    response.flags := c_ipc_flag_response;
    response.request_id := request.request_id;
    response.context_id := request.context_id;
    response.generation_id := request.generation_id;
    response.payload := nil;
end;

procedure TncIpcDispatcher.SetErrorResponse(const request: TncIpcEnvelope;
    out response: TncIpcEnvelope; const error_code: Cardinal;
    const error_message: string);
begin
    InitializeResponse(request, response);
    response.message_type := imt_error;
    response.flags := c_ipc_flag_response or c_ipc_flag_error;
    response.payload := nc_encode_error_payload(error_code, error_message);
end;

function TncIpcDispatcher.RequireEmptyPayload(const request: TncIpcEnvelope;
    out response: TncIpcEnvelope): Boolean;
begin
    Result := Length(request.payload) = 0;
    if not Result then
        SetErrorResponse(request, response,
            c_ipc_dispatch_error_invalid_payload,
            'This request requires an empty payload');
end;

procedure TncIpcDispatcher.DispatchRequest(const request: TncIpcEnvelope;
    out response: TncIpcEnvelope);
var
    active, include_custom_phrases, surrounding_reported: Boolean;
    surrounding_text: string;
    cursor_offset: Integer;
    candidate_index, page_index, import_entries, import_count: Integer;
    import_path: string;
    revision: QWord;
    remove: Boolean;
    expected_query, expected_text, expected_comment: string;
    key_event: TncKeyEvent;
    engine_result: TncEngineResult;
    engine_state, previous_state: TncEngineState;
    payload_error: string;
    operation_succeeded: Boolean;
begin
    InitializeResponse(request, response);
    if (request.flags and c_ipc_known_flags) <> 0 then
    begin
        SetErrorResponse(request, response, c_ipc_dispatch_error_invalid_request,
            'Responses cannot be dispatched as requests');
        Exit;
    end;
    if (request.flags and not c_ipc_known_flags) <> 0 then
    begin
        SetErrorResponse(request, response, c_ipc_dispatch_error_invalid_request,
            'Request contains unknown flags');
        Exit;
    end;

    case request.message_type of
        imt_ping:
            begin
                response.message_type := imt_pong;
                response.payload := Copy(request.payload, 0,
                    Length(request.payload));
            end;
        imt_create_context:
            begin
                if not RequireEmptyPayload(request, response) then
                    Exit;
                operation_succeeded := FEngine.CreateContext(request.context_id);
                if not operation_succeeded then
                    SetErrorResponse(request, response,
                        c_ipc_dispatch_error_operation_failed,
                        'Unable to create input context');
            end;
        imt_destroy_context:
            begin
                if not RequireEmptyPayload(request, response) then
                    Exit;
                operation_succeeded := FEngine.DestroyContext(request.context_id);
                if not operation_succeeded then
                    SetErrorResponse(request, response,
                        c_ipc_dispatch_error_operation_failed,
                        'Unable to destroy input context');
            end;
        imt_reset_context:
            begin
                if not RequireEmptyPayload(request, response) then
                    Exit;
                operation_succeeded := FEngine.ResetContext(request.context_id,
                    request.generation_id);
                if not operation_succeeded then
                    SetErrorResponse(request, response,
                        c_ipc_dispatch_error_operation_failed,
                        'Unable to reset input context');
            end;
        imt_set_active:
            begin
                if not nc_try_decode_set_active_payload(request.payload, active,
                    payload_error) then
                begin
                    SetErrorResponse(request, response,
                        c_ipc_dispatch_error_invalid_payload, payload_error);
                    Exit;
                end;
                operation_succeeded := FEngine.SetActive(request.context_id,
                    active, request.generation_id);
                if not operation_succeeded then
                    SetErrorResponse(request, response,
                        c_ipc_dispatch_error_operation_failed,
                        'Unable to update input context activation');
            end;
        imt_set_surrounding:
            begin
                if not nc_try_decode_surrounding_payload(request.payload,
                    surrounding_text, cursor_offset, surrounding_reported, payload_error) then
                begin
                    SetErrorResponse(request, response,
                        c_ipc_dispatch_error_invalid_payload, payload_error);
                    Exit;
                end;
                operation_succeeded := FEngine.SetSurrounding(request.context_id,
                    surrounding_text, cursor_offset, request.generation_id, surrounding_reported);
                if not operation_succeeded then
                    SetErrorResponse(request, response,
                        c_ipc_dispatch_error_operation_failed,
                        'Unable to update surrounding text');
            end;
        imt_process_key:
            begin
                if not nc_try_decode_key_event_payload(request.payload, key_event,
                    payload_error) then
                begin
                    SetErrorResponse(request, response,
                        c_ipc_dispatch_error_invalid_payload, payload_error);
                    Exit;
                end;
                engine_result := FEngine.ProcessKey(request.context_id,
                    request.generation_id, key_event);
                response.message_type := imt_engine_result;
                response.payload := nc_encode_engine_result_payload(engine_result);
            end;
        imt_poll_result:
            begin
                if not RequireEmptyPayload(request, response) then
                    Exit;
                engine_result := FEngine.PollResult(request.context_id,
                    request.generation_id);
                response.message_type := imt_engine_result;
                response.payload := nc_encode_engine_result_payload(
                    engine_result);
            end;
        imt_candidate_action:
            begin
                if not nc_try_decode_candidate_action_payload(request.payload,
                    revision, page_index, candidate_index, remove,
                    expected_query, expected_text, expected_comment, payload_error) then
                begin
                    SetErrorResponse(request, response,
                        c_ipc_dispatch_error_invalid_payload, payload_error);
                    Exit;
                end;
                engine_result := FEngine.CandidateActionVerified(request.context_id,
                    request.generation_id, revision, page_index, candidate_index,
                    remove, expected_query, expected_text, expected_comment);
                response.message_type := imt_engine_result;
                response.payload := nc_encode_engine_result_payload(engine_result);
            end;
        imt_remove_candidate:
            begin
                if not nc_try_decode_remove_candidate_payload(request.payload,
                    candidate_index, expected_query, expected_text,
                    expected_comment, payload_error) then
                begin
                    SetErrorResponse(request, response,
                        c_ipc_dispatch_error_invalid_payload, payload_error);
                    Exit;
                end;
                engine_result := FEngine.RemoveCandidateVerified(request.context_id,
                    request.generation_id, candidate_index, expected_query,
                    expected_text, expected_comment);
                response.message_type := imt_engine_result;
                response.payload := nc_encode_engine_result_payload(engine_result);
            end;
        imt_get_state:
            begin
                // Keystroke clients only need flags and shortcuts. Keep the
                // full phrase list off this hot path; an empty request remains
                // the backwards-compatible complete settings read.
                include_custom_phrases := True;
                if (Length(request.payload) <> 0) and
                    not nc_try_decode_set_active_payload(request.payload,
                        include_custom_phrases, payload_error) then
                begin
                    SetErrorResponse(request, response,
                        c_ipc_dispatch_error_invalid_payload, payload_error);
                    Exit;
                end;
                operation_succeeded := FEngine.GetState(engine_state);
                if operation_succeeded then
                    response.payload := nc_encode_engine_state_payload(
                        engine_state, include_custom_phrases)
                else
                    SetErrorResponse(request, response,
                        c_ipc_dispatch_error_operation_failed,
                        'Unable to read engine state');
            end;
        imt_set_state:
            begin
                if not nc_try_decode_engine_state_payload(request.payload,
                    engine_state, payload_error) then
                begin
                    SetErrorResponse(request, response,
                        c_ipc_dispatch_error_invalid_payload, payload_error);
                    Exit;
                end;
                // Partial and older clients must preserve fields they cannot
                // express, including phrases and candidate-selection keys.
                if (request.payload[0] < c_ipc_engine_state_schema_version) and (request.payload[1] = 0) then
                begin
                    if not FEngine.GetState(previous_state) then
                    begin
                        SetErrorResponse(request, response,
                            c_ipc_dispatch_error_operation_failed, 'Unable to read engine state');
                        Exit;
                    end;
                    if (request.payload[0] < 9) or not Odd(request.payload[0]) then
                        engine_state.custom_phrases := previous_state.custom_phrases;
                    if request.payload[0] < 22 then
                    begin
                        engine_state.candidate_reading_hint := previous_state.candidate_reading_hint;
                        engine_state.wubi_auto_commit := previous_state.wubi_auto_commit;
                    end;
                    if request.payload[0] < 20 then
                    begin
                        engine_state.emoji_candidates := previous_state.emoji_candidates;
                        engine_state.shuangpin_full_pinyin := previous_state.shuangpin_full_pinyin;
                    end;
                    if request.payload[0] < 18 then
                        engine_state.tab_memory := previous_state.tab_memory;
                    if request.payload[0] < 16 then
                    begin
                        engine_state.wubi_mixed := previous_state.wubi_mixed;
                        engine_state.wubi_context_order := previous_state.wubi_context_order;
                        if previous_state.candidate_page_key_scheme > cpks_shift_tab then
                            engine_state.candidate_page_key_scheme := previous_state.candidate_page_key_scheme;
                        if previous_state.second_third_candidate_keys > stck_semicolon_quote then
                            engine_state.second_third_candidate_keys := previous_state.second_third_candidate_keys;
                        if previous_state.select_character_keys > sck_brackets then
                            engine_state.select_character_keys := previous_state.select_character_keys;
                    end;
                    if request.payload[0] < 14 then
                    begin
                        engine_state.candidate_vertical := previous_state.candidate_vertical and not engine_state.candidate_expand_on_paging;
                    end;
                    if request.payload[0] < 10 then
                        engine_state.second_third_candidate_keys := previous_state.second_third_candidate_keys;
                    if request.payload[0] < 12 then
                        engine_state.select_character_keys := previous_state.select_character_keys;
                end;
                operation_succeeded := FEngine.SetState(engine_state);
                if not operation_succeeded then
                    SetErrorResponse(request, response,
                        c_ipc_dispatch_error_operation_failed,
                        'Unable to update engine state');
            end;
        imt_shutdown:
            begin
                if not RequireEmptyPayload(request, response) then
                    Exit;
                FShutdownRequested := True;
            end;
        imt_import_user_words, imt_export_user_words, imt_forget_user_words:
            begin
                if not nc_try_decode_import_user_words_payload(request.payload, import_path, payload_error) then
                begin
                    SetErrorResponse(request, response, c_ipc_dispatch_error_invalid_payload, payload_error);
                    Exit;
                end;
                case request.message_type of
                    imt_import_user_words:
                        operation_succeeded := FEngine.ImportUserWords(import_path, import_entries, import_count);
                    imt_export_user_words:
                        begin
                            operation_succeeded := FEngine.ExportUserWords(import_path, import_count);
                            import_entries := import_count;
                        end;
                    imt_forget_user_words:
                        begin
                            operation_succeeded := FEngine.ForgetUserWords(import_path, import_count);
                            import_entries := import_count;
                        end;
                else
                    operation_succeeded := False;
                end;
                if not operation_succeeded then
                    SetErrorResponse(request, response, c_ipc_dispatch_error_operation_failed,
                        'Unable to complete the learned-word operation')
                else
                    response.payload := nc_encode_import_user_words_result(import_entries, import_count);
            end;
        imt_clear_user_dictionary:
            begin
                if not RequireEmptyPayload(request, response) then
                    Exit;
                operation_succeeded := FEngine.ClearUserDictionary;
                if not operation_succeeded then
                    SetErrorResponse(request, response,
                        c_ipc_dispatch_error_operation_failed,
                        'Unable to clear user dictionary');
            end;
    else
        SetErrorResponse(request, response, c_ipc_dispatch_error_unsupported,
            'IPC request type is not implemented');
    end;
end;

end.
