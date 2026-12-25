#pragma once
#include <cstdint>
#include <string>
#include <vector>
#include <stdexcept>

namespace cassotis {
using Bytes = std::vector<uint8_t>;
struct Writer {
    Bytes data;
    void u8(uint8_t v) { data.push_back(v); }
    void u16(uint16_t v);
    void u32(uint32_t v);
    void u64(uint64_t v);
    void string(const std::string &v);
    void schema(uint16_t version = 1) { u16(version); u16(0); }
};
struct Reader {
    const Bytes &data;
    size_t offset = 0;
    explicit Reader(const Bytes &v) : data(v) {}
    uint8_t u8();
    uint16_t u16();
    uint32_t u32();
    uint64_t u64();
    std::string string();
    uint16_t schema();
    void end();
};
struct Candidate {
    std::string text, comment;
    uint8_t source = 0, kind = 0;
    bool deletable = false;
    std::string reading{};
};
struct CandidatePage {
    int32_t page = 0;
    std::vector<Candidate> candidates;
};
struct PreeditWarning { uint32_t start = 0, length = 0; uint8_t kind = 0; };
enum class CompletionSource : uint8_t { None, UserExact, BaseExact, Transition, LongTransition, LongNeural, DocumentCopy, ExactTailFallback, CustomPhrase, Wubi, Address, TypedMemory, SyllableCompletion, SymbolPanel };
enum class LeftContextSource : uint8_t { None, Segment, Document, Session };
struct Result {
    bool handled = false, pending = false, vertical = false, openSymbolPanel = false;
    int32_t selected = -1, page = 0, pages = 0;
    int32_t preeditCaret = -1; // UTF-16 units in the displayed preedit.
    std::string commit, preedit, query, completion, firstCandidateWubiCode;
    std::string selectionKeys = "123456789", rawInput;
    bool rawSelected = false;
    CompletionSource completionSource = CompletionSource::None;
    bool debugContextEnabled = false, debugContextReported = false;
    std::string debugContext;
    LeftContextSource debugContextSource = LeftContextSource::None;
    std::vector<Candidate> candidates;
    std::vector<CandidatePage> candidatePages;
    uint64_t candidateRevision = 0;
    std::vector<PreeditWarning> warnings;
};
struct Key {
    uint16_t special = 0, precedingDigit = 0;
    uint32_t modifiers = 0, scan = 0;
    bool release = false, repeat = false;
    uint64_t timestamp = 0;
    std::string text, documentTypedText;
};
struct Shortcut { uint16_t key = 0; uint8_t modifiers = 0; bool disabled = false; };
struct UserWordImportResult { uint32_t entries = 0, imported = 0; };
UserWordImportResult decodeUserWordImportResult(const Bytes &data);
struct CustomPhrase { std::string shortcut, text; bool asCandidate = false; };
bool candidatePhraseAllowed(const std::string &text);
struct State {
    uint8_t mode = 0, dictionary = 0, scheme = 0, flags = 34;
    uint32_t fuzzy = 0;
    std::string punctuationASCII = "-#*+_=`~[]<>|@";
    bool autoEnglish = true;
    bool wubiMixed = false, wubiContextOrder = true, tabMemory = true;
    bool wubiAutoCommit = true, candidateReadingHint = true;
    bool emojiCandidates = true, shuangpinFullPinyin = false;
    bool includesCustomPhrases = true;
    std::vector<CustomPhrase> customPhrases;
    uint8_t pageKeys = 0, completionKey = 0, pageSize = 5;
    uint8_t secondThirdKeys = 0;
    uint8_t selectCharacterKeys = 0;
    Shortcut shortcuts[5];
};
enum class CandidateKeyPair { None, MinusEqual, Brackets, CommaPeriod, SemicolonQuote };
CandidateKeyPair pageKeyPair(uint8_t setting);
CandidateKeyPair secondThirdKeyPair(uint8_t setting);
CandidateKeyPair selectCharacterKeyPair(uint8_t setting);
std::string normalizePunctuationASCII(const std::string &value);
Bytes encodeKey(const Key &key);
Result decodeResult(const Bytes &data);
Bytes encodeState(const State &state);
State decodeState(const Bytes &data);

// One connection owns one context. A timed-out transaction closes the socket:
// no reply from that engine generation can be applied to a later client.
class EngineClient {
    int fd_ = -1;
    uint64_t request_ = 0, generation_ = 0;
    UserWordImportResult wordFileOperation(uint16_t type, const std::string &path, int timeoutMs);
    Bytes transact(uint16_t type, const Bytes &payload, int timeoutMs = 1000, bool keepGeneration = false);
public:
    ~EngineClient() { disconnect(); }
    EngineClient() = default;
    EngineClient(const EngineClient &) = delete;
    EngineClient &operator=(const EngineClient &) = delete;
    bool connect(const std::string &path);
    bool connected() const { return fd_ >= 0; }
    void disconnect();
    void active(bool value);
    void reset();
    void surrounding(const std::string &text, int32_t cursor, bool reported = true);
    Result key(const Key &value, bool cursorOnly = false);
    Result poll();
    Result removeCandidate(int32_t index, const std::string &query, const Candidate &expected);
    Result candidateAction(uint64_t revision, int32_t page, int32_t index, bool remove,
        const std::string &query, const Candidate &expected);
    State state(bool includeCustomPhrases = true);
    void setState(const State &state);
    void clearLearning();
    UserWordImportResult importUserWords(const std::string &path);
    uint32_t exportUserWords(const std::string &path);
    uint32_t forgetUserWords(const std::string &path);
};
}
