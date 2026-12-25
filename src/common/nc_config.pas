unit nc_config;

{$codepage utf8}
{$mode delphiunicode}
{$H+}

interface

uses
    nc_types;

function get_default_dictionary_path_simplified: string;
function get_default_dictionary_path_traditional: string;
function get_default_wubi_table_path: string;
procedure nc_normalize_wubi_mixed_config(var config: TncEngineConfig);
function get_default_user_dictionary_path: string;
procedure nc_normalize_input_state(var state: TncEngineState);
function nc_default_engine_config: TncEngineConfig;
function nc_normalize_punctuation_ascii_symbols(const value: string): string;

function get_default_shape_table_path(const traditional: Boolean): string;
function get_default_emoji_table_path(const traditional: Boolean): string;

implementation

uses
    SysUtils,
    nc_shortcut;

function nc_normalize_punctuation_ascii_symbols(const value: string): string;
var symbol: Char;
begin
    Result := '';
    for symbol in value do
        if CharInSet(symbol, ['!'..'/', ':'..'@', '['..'`', '{'..'~']) and
            (Pos(symbol, Result) = 0) then Result := Result + symbol;
end;

function get_user_data_path(const file_name: string): string;
var directory: string;
begin
    directory := GetEnvironmentVariable('CASSOTIS_DATA_DIRECTORY');
    if directory = '' then
        directory := IncludeTrailingPathDelimiter(GetEnvironmentVariable('HOME')) +
            'Library/Application Support/CassotisIME';
    Result := IncludeTrailingPathDelimiter(directory) + file_name;
end;

function get_install_data_path(const file_name: string): string;
var directory: string;
begin
    directory := ExtractFileDir(ExpandFileName(ParamStr(0)));
    Result := ExpandFileName(IncludeTrailingPathDelimiter(directory) +
        '../Resources/dictionaries/' + file_name);
    if not FileExists(Result) then
        Result := ExpandFileName(IncludeTrailingPathDelimiter(directory) +
            '../../dictionaries/' + file_name);
    if not FileExists(Result) then Result := '';
end;

function get_base_dictionary_path(const environment_name: string;
    const file_name: string): string;
var
    user_path: string;
    install_path: string;
begin
    Result := GetEnvironmentVariable(environment_name);
    if Result <> '' then
        Exit;
    user_path := get_user_data_path(file_name);
    if (user_path <> '') and FileExists(user_path) then
        Exit(user_path);
    install_path := get_install_data_path(file_name);
    if install_path <> '' then
        Exit(install_path);
    Result := get_install_data_path(file_name);
end;

function get_default_dictionary_path_simplified: string;
begin
    Result := get_base_dictionary_path('CASSOTIS_DICTIONARY', 'dict_sc.db');
end;

function get_default_dictionary_path_traditional: string;
begin
    Result := get_base_dictionary_path('CASSOTIS_DICTIONARY_TC', 'dict_tc.db');
end;

function get_default_shape_table_path(const traditional: Boolean): string;
begin
    if traditional then
        Result := get_base_dictionary_path('CASSOTIS_SHAPE_TABLE_TC', 'shape_input_tc.txt')
    else
        Result := get_base_dictionary_path('CASSOTIS_SHAPE_TABLE', 'shape_input_sc.txt');
end;

function get_default_emoji_table_path(const traditional: Boolean): string;
begin
    if traditional then
        Result := get_base_dictionary_path('CASSOTIS_EMOJI_TABLE_TC', 'emoji_tc.txt')
    else
        Result := get_base_dictionary_path('CASSOTIS_EMOJI_TABLE', 'emoji_sc.txt');
end;

function get_default_wubi_table_path: string;
begin
    Result := get_base_dictionary_path('CASSOTIS_WUBI_TABLE', 'wubi86_table.txt');
end;

procedure nc_normalize_wubi_mixed_config(var config: TncEngineConfig);
begin
    if config.wubi_mixed then
    begin
        config.pinyin_input_scheme := pis_full_pinyin;
        config.dictionary_variant := dv_simplified;
    end;
end;

function get_default_user_dictionary_path: string;
begin
    Result := GetEnvironmentVariable('CASSOTIS_USER_DICTIONARY');
    if Result = '' then
        Result := get_user_data_path('user_dict.db');
end;

procedure nc_normalize_input_state(var state: TncEngineState);
begin
    if state.wubi_mixed then
    begin
        state.pinyin_scheme := pis_full_pinyin;
        state.dictionary_variant := dv_simplified;
    end;
    state.second_third_candidate_keys := nc_resolve_second_third_candidate_keys(
        state.second_third_candidate_keys, state.candidate_page_key_scheme);
    state.select_character_keys := nc_resolve_select_character_keys(
        state.select_character_keys, state.candidate_page_key_scheme, state.second_third_candidate_keys);
end;

function nc_default_engine_config: TncEngineConfig;
begin
    Result := Default(TncEngineConfig);
    Result.input_mode := im_chinese;
    Result.pinyin_input_scheme := pis_full_pinyin;
    Result.max_candidates := 100;
    Result.enable_ctrl_space_toggle := True;
    Result.enable_shift_space_full_width_toggle := True;
    Result.enable_ctrl_period_punct_toggle := True;
    Result.punctuation_full_width := True;
    Result.decimal_period_after_digit := True;
    Result.punctuation_ascii_symbols := c_markdown_punctuation_ascii_symbols;
    Result.auto_english := True;
    Result.custom_phrases := nil;
    Result.enable_segment_candidates := True;
    Result.segment_head_only_multi_syllable := True;
    Result.candidate_font_name := c_default_candidate_font_name;
    Result.candidate_font_size := c_default_candidate_font_size;
    Result.candidate_page_size := c_default_candidate_page_size;
    Result.candidate_expand_on_paging := False;
    Result.candidate_vertical := False;
    Result.candidate_page_key_scheme := cpks_minus_plus;
    Result.one_key_completion_key := ock_tab;
    Result.second_third_candidate_keys := stck_none;
    Result.select_character_keys := sck_none;
    Result.candidate_color_scheme := c_default_candidate_color_scheme;
    Result.dictionary_variant := dv_simplified;
    Result.shortcuts := nc_default_shortcut_config;
    Result.wubi_context_order := True;
    Result.wubi_auto_commit := True;
    Result.candidate_reading_hint := True;
    Result.tab_memory := True;
    Result.emoji_candidates := True;
end;

end.
