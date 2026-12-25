#include "EngineClient.hpp"
#include <algorithm>
#include <cerrno>
#include <chrono>
#include <cstring>
#include <fcntl.h>
#include <poll.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <unistd.h>

namespace cassotis {
static constexpr size_t maxPayload = 16 * 1024 * 1024;
static void require(bool ok, const char *message) {
    if (!ok) throw std::runtime_error(message);
}
void Writer::u16(uint16_t v) { for (int i=0;i<2;++i) u8(v >> (8*i)); }
void Writer::u32(uint32_t v) { for (int i=0;i<4;++i) u8(v >> (8*i)); }
void Writer::u64(uint64_t v) { for (int i=0;i<8;++i) u8(v >> (8*i)); }
void Writer::string(const std::string &v) {
    require(v.size() <= 1024*1024, "IPC string too long");
    u32(static_cast<uint32_t>(v.size())); data.insert(data.end(), v.begin(), v.end());
}
uint8_t Reader::u8() { require(offset < data.size(), "Truncated IPC payload"); return data[offset++]; }
uint16_t Reader::u16() { uint16_t v=0; for(int i=0;i<2;++i) v |= uint16_t(u8()) << (8*i); return v; }
uint32_t Reader::u32() { uint32_t v=0; for(int i=0;i<4;++i) v |= uint32_t(u8()) << (8*i); return v; }
uint64_t Reader::u64() { uint64_t v=0; for(int i=0;i<8;++i) v |= uint64_t(u8()) << (8*i); return v; }
static bool validUTF8(const uint8_t *s, size_t n) {
    for (size_t i=0;i<n;) {
        uint32_t c=s[i++]; int extra=0; uint32_t minimum=0;
        if(c<0x80) continue;
        if(c>=0xc2 && c<=0xdf) { extra=1; c&=31; minimum=0x80; }
        else if(c>=0xe0 && c<=0xef) { extra=2; c&=15; minimum=0x800; }
        else if(c>=0xf0 && c<=0xf4) { extra=3; c&=7; minimum=0x10000; }
        else return false;
        if(i+extra>n) return false;
        while(extra--) { uint8_t b=s[i++]; if((b&0xc0)!=0x80) return false; c=(c<<6)|(b&63); }
        if(c<minimum || c>0x10ffff || (c>=0xd800 && c<=0xdfff)) return false;
    }
    return true;
}
std::string Reader::string() {
    size_t n=u32(); require(n<=1024*1024 && n<=data.size()-offset,"Invalid IPC string length");
    require(validUTF8(data.data()+offset,n),"Invalid IPC UTF-8");
    std::string s(reinterpret_cast<const char *>(data.data()+offset),n); offset+=n; return s;
}
uint16_t Reader::schema() { auto v=u16(); require(u16()==0,"Invalid schema flags"); return v; }
void Reader::end() { require(offset==data.size(),"Trailing IPC payload"); }
Bytes encodeKey(const Key &k) {
    Writer w; w.schema(k.documentTypedText.empty()?2:3); w.u16(k.special); w.u16(0); w.u32(k.modifiers); w.u32(k.scan);
    w.u32((k.release?1:0)|(k.repeat?2:0)); w.u64(k.timestamp); w.string(k.text); w.u16(k.precedingDigit); w.u16(0);
    if(!k.documentTypedText.empty()) w.string(k.documentTypedText);
    return w.data;
}
static Candidate readCandidate(Reader &r) {
    Candidate c; c.source=r.u8(); c.kind=r.u8(); auto weight=r.u8(), deletable=r.u8();
    require(c.source<=5 && c.kind<=2 && weight<=1 && deletable<=1,"Invalid candidate flags"); c.deletable=deletable;
    for(int j=0;j<3;++j) r.u32(); require(!(r.u32()&~2047u),"Invalid fuzzy rules");
    c.text=r.string(); c.comment=r.string(); return c;
}
static bool sameCandidate(const Candidate &a,const Candidate &b) {
    return a.text==b.text && a.comment==b.comment && a.source==b.source && a.kind==b.kind && a.deletable==b.deletable;
}
Result decodeResult(const Bytes &data) {
    Reader r(data); auto version=r.schema(); require(version>=1 && version<=11,"Unsupported result schema"); Result v;
    auto handled=r.u8(); require(handled<=1 && r.u16()==0,"Invalid result flags"); v.handled=handled;
    auto flags=r.u8(); require((flags&~1)==0,"Invalid result flags"); v.pending=flags&1;
    v.selected=int32_t(r.u32()); v.page=int32_t(r.u32()); v.pages=int32_t(r.u32()); auto error=r.u32();
    v.commit=r.string(); v.preedit=r.string(); v.query=r.string(); v.completion=r.string(); auto message=r.string();
    auto count=r.u32(); require(count<=256,"Too many candidates");
    for(uint32_t i=0;i<count;++i) {
        v.candidates.push_back(readCandidate(r));
    }
    if(version>=2) {
        auto count=r.u32(); require(count<=1024,"Too many preedit warnings");
        size_t units=0;
        for(unsigned char c:v.preedit) if((c&0xc0)!=0x80) units+=c>=0xf0?2:1;
        uint32_t previous=0;
        for(uint32_t i=0;i<count;++i) {
            PreeditWarning span; span.start=r.u32(); span.length=r.u32(); span.kind=r.u8();
            require(r.u8()==0 && r.u16()==0,"Invalid warning flags");
            require(span.kind<=1 && span.start>=previous && span.length>0 &&
                span.start<=units && span.length<=units-span.start,"Invalid preedit warning range");
            previous=span.start+span.length; v.warnings.push_back(span);
        }
    }
    if(version>=3) {
        auto source=r.u8();
        require((source>0 || version>=4) && source<=uint8_t(CompletionSource::SymbolPanel) &&
            ((source==0)==v.completion.empty()) &&
            r.u8()==0 && r.u16()==0,"Invalid completion source");
        v.completionSource=CompletionSource(source);
    } else if(!v.completion.empty()) v.completionSource=CompletionSource::BaseExact;
    if(version>=4) {
        v.candidateRevision=r.u64(); auto rows=r.u32();
        require(v.candidateRevision && rows<=3,"Invalid candidate viewport");
        bool activeFound=count==0 && rows==0;
        int32_t previous=-1;
        for(uint32_t row=0;row<rows;++row) {
            CandidatePage page; page.page=int32_t(r.u32()); auto n=r.u32();
            require(n>0 && n<=9 && page.page>=0 && page.page<v.pages &&
                (row==0 || page.page==previous+1),"Invalid candidate row");
            previous=page.page;
            for(uint32_t i=0;i<n;++i) page.candidates.push_back(readCandidate(r));
            if(page.page==v.page) {
                activeFound=true;
                require(page.candidates.size()==v.candidates.size() &&
                    std::equal(page.candidates.begin(),page.candidates.end(),v.candidates.begin(),sameCandidate),
                    "Inconsistent active candidate row");
            }
            v.candidatePages.push_back(std::move(page));
        }
        require(activeFound,"Missing active candidate row");
    }
    if(version>=5) {
        v.selectionKeys=r.string();
        require(v.selectionKeys.empty() || v.selectionKeys=="abcd" || v.selectionKeys=="123456789",
            "Invalid candidate selection keys");
    }
    if(version>=6) {
        v.rawInput=r.string(); auto selected=r.u8();
        require(selected<=1 && (v.rawInput.empty() || (v.rawInput.size()>=2 && v.rawInput.size()<=32)) &&
            std::all_of(v.rawInput.begin(),v.rawInput.end(),[](unsigned char c){return (c>='a' && c<='z') || (c>='A' && c<='Z');}) &&
            (!selected || (!v.rawInput.empty() && v.page==0)),"Invalid raw input candidate");
        v.rawSelected=selected;
    }
    if(version>=7) {
        auto enabled=r.u8(),source=r.u8(),reported=r.u8();
        require(enabled<=1 && source<=uint8_t(LeftContextSource::Session) && reported<=1 && r.u8()==0,
            "Invalid debug context flags");
        v.debugContext=r.string();
        require(enabled || (source==0 && !reported && v.debugContext.empty()),"Unexpected debug context");
        v.debugContextEnabled=enabled; v.debugContextReported=reported;
        v.debugContextSource=LeftContextSource(source);
    }
    if(version>=8) { auto vertical=r.u8(); require(vertical<=1,"Invalid candidate layout"); v.vertical=vertical; }
    if(version>=9) v.firstCandidateWubiCode=r.string();
    if(version>=10) {
        auto caret=r.u32();
        uint32_t units=0;
        for(unsigned char c:v.preedit) {
            if((c&0xc0)==0x80) continue;
            require(c<0xf0 || caret!=units+1,"Preedit caret splits a surrogate pair");
            units+=c>=0xf0?2:1;
        }
        require(caret<=units || (version>=11 && caret==UINT32_MAX),"Invalid preedit caret");
        v.preeditCaret=int32_t(caret);
    }
    if(version>=11) {
        auto open=r.u8(); require(open<=1,"Invalid symbol panel action");
        v.openSymbolPanel=open;
        for(auto &row:v.candidatePages) {
            for(auto &candidate:row.candidates) candidate.reading=r.string();
            if(row.page==v.page) v.candidates=row.candidates;
        }
    }
    r.end(); require(v.selected>=-1 && v.selected<int32_t(count),"Invalid candidate selection");
    require(v.page>=0 && v.pages>=0 && (v.pages==0 || v.page<v.pages),"Invalid candidate page");
    if(error) throw std::runtime_error("Engine error: "+message);
    return v;
}
std::string normalizePunctuationASCII(const std::string &value) {
    std::string result;
    for(unsigned char c:value)
        if(((c>=33 && c<=47) || (c>=58 && c<=64) || (c>=91 && c<=96) || (c>=123 && c<=126)) &&
            result.find(c)==std::string::npos) result+=c;
    return result;
}
CandidateKeyPair pageKeyPair(uint8_t setting) {
    constexpr CandidateKeyPair pairs[]={CandidateKeyPair::MinusEqual,CandidateKeyPair::Brackets,
        CandidateKeyPair::CommaPeriod,CandidateKeyPair::None,CandidateKeyPair::SemicolonQuote};
    return setting<std::size(pairs)?pairs[setting]:CandidateKeyPair::None;
}
CandidateKeyPair secondThirdKeyPair(uint8_t setting) {
    constexpr CandidateKeyPair pairs[]={CandidateKeyPair::None,CandidateKeyPair::SemicolonQuote,
        CandidateKeyPair::MinusEqual,CandidateKeyPair::Brackets,CandidateKeyPair::CommaPeriod};
    return setting<std::size(pairs)?pairs[setting]:CandidateKeyPair::None;
}
CandidateKeyPair selectCharacterKeyPair(uint8_t setting) {
    constexpr CandidateKeyPair pairs[]={CandidateKeyPair::None,CandidateKeyPair::Brackets,
        CandidateKeyPair::MinusEqual,CandidateKeyPair::CommaPeriod,CandidateKeyPair::SemicolonQuote};
    return setting<std::size(pairs)?pairs[setting]:CandidateKeyPair::None;
}
static void normalizeInputSettings(State &s) {
    if(s.wubiMixed) { s.scheme=0; s.dictionary=0; }
    auto page=pageKeyPair(s.pageKeys);
    if(secondThirdKeyPair(s.secondThirdKeys)==page) s.secondThirdKeys=0;
    auto character=selectCharacterKeyPair(s.selectCharacterKeys);
    if(character==page || character==secondThirdKeyPair(s.secondThirdKeys)) s.selectCharacterKeys=0;
}
bool candidatePhraseAllowed(const std::string &text) {
    if(text.empty() || text.size()>16 ||
       !validUTF8(reinterpret_cast<const uint8_t *>(text.data()),text.size())) return false;
    // Count Unicode scalars, just like the Pascal engine and Windows importer.
    unsigned count=0;
    for(unsigned char c:text) {
        if(c<0x20 || ((c&0xc0)!=0x80 && ++count>4)) return false;
    }
    return text.find("\xC2\x85")==std::string::npos && text.find("\xE2\x80\xA8")==std::string::npos &&
        text.find("\xE2\x80\xA9")==std::string::npos;
}
Bytes encodeState(const State &settings) {
    State s=settings; normalizeInputSettings(s);
    Writer w; w.schema(s.includesCustomPhrases?23:22); w.u8(s.mode); w.u8(s.dictionary); w.u8(s.scheme); w.u8(s.flags);
    w.u32(s.fuzzy); w.u8(s.pageKeys); w.u8(s.completionKey); w.u8(s.pageSize); w.u8(0);
    for(auto &k:s.shortcuts) { w.u16(k.key); w.u8(k.modifiers); w.u8(0); }
    uint8_t disabled=0; for(int i=0;i<5;++i) if(s.shortcuts[i].disabled) disabled|=1<<i;
    w.u8(disabled); w.u8(0); w.u16(0);
    w.u8(s.autoEnglish); w.u8(0); w.u16(0); w.string(normalizePunctuationASCII(s.punctuationASCII));
    if(s.includesCustomPhrases) {
        require(s.customPhrases.size()<=1024,"Too many custom phrases");
        w.u32(uint32_t(s.customPhrases.size()));
        for(const auto &phrase:s.customPhrases) {
            require(!phrase.asCandidate || candidatePhraseAllowed(phrase.text),"Invalid first-candidate phrase");
            w.string(phrase.shortcut); w.string(phrase.text); w.u8(phrase.asCandidate);
        }
    }
    w.u8(s.secondThirdKeys); w.u8(0); w.u16(0);
    w.u8(s.selectCharacterKeys); w.u8(0); w.u16(0);
    w.u8(s.wubiMixed); w.u8(s.wubiContextOrder); w.u16(0); w.u8(s.tabMemory);
    w.u8(s.emojiCandidates); w.u8(s.shuangpinFullPinyin);
    w.u8(s.wubiAutoCommit); w.u8(s.candidateReadingHint);
    return w.data;
}
State decodeState(const Bytes &data) {
    Reader r(data); auto schema=r.schema(); require(schema>=4 && schema<=23,"Unsupported state schema"); State s;
    s.includesCustomPhrases=schema>=9 && (schema%2)==1;
    s.mode=r.u8(); s.dictionary=r.u8(); s.scheme=r.u8(); s.flags=r.u8(); s.fuzzy=r.u32();
    s.pageKeys=r.u8(); s.completionKey=r.u8(); s.pageSize=r.u8(); require(r.u8()==0,"Invalid state flags");
    for(auto &k:s.shortcuts) { k.key=r.u16(); k.modifiers=r.u8(); require(r.u8()==0 && !(k.modifiers&~7),"Invalid shortcut"); }
    if(schema>=5) {
        auto mask=r.u8(); require(!(mask&~31) && r.u8()==0 && r.u16()==0,"Invalid shortcut mask");
        for(int i=0;i<5;++i) s.shortcuts[i].disabled=mask&(1<<i);
    }
    if(schema>=8) {
        auto enabled=r.u8(); require(enabled<=1 && r.u8()==0 && r.u16()==0,"Invalid English preference");
        s.autoEnglish=enabled; s.punctuationASCII=r.string();
        require(s.punctuationASCII==normalizePunctuationASCII(s.punctuationASCII),"Invalid punctuation symbols");
    }
    if(s.includesCustomPhrases) {
        auto count=r.u32(); require(count<=1024,"Too many custom phrases");
        for(uint32_t i=0;i<count;++i) {
            CustomPhrase phrase{r.string(),r.string()};
            if(schema>=21) {
                auto flag=r.u8();
                require(flag<=1 && (!flag || candidatePhraseAllowed(phrase.text)),"Invalid first-candidate phrase");
                phrase.asCandidate=flag;
            }
            require(!phrase.shortcut.empty() && phrase.shortcut.size()<=32 &&
                phrase.shortcut.find_first_not_of("abcdefghijklmnopqrstuvwxyz")==std::string::npos &&
                !phrase.text.empty() && phrase.text.size()<=4096*3,"Invalid custom phrase");
            s.customPhrases.push_back(std::move(phrase));
        }
    }
    if(schema>=10) {
        s.secondThirdKeys=r.u8();
        require(s.secondThirdKeys<=(schema>=16?4:1) && r.u8()==0 && r.u16()==0,"Invalid second/third candidate keys");
    }
    if(schema>=12) {
        s.selectCharacterKeys=r.u8();
        require(s.selectCharacterKeys<=(schema>=16?4:1) && r.u8()==0 && r.u16()==0,"Invalid character-selection keys");
    }
    if(schema>=16) {
        auto mixed=r.u8(), order=r.u8();
        require(mixed<=1 && order<=1 && r.u16()==0,"Invalid Wubi input settings");
        s.wubiMixed=mixed; s.wubiContextOrder=order;
    }
    if(schema>=18) { auto memory=r.u8(); require(memory<=1,"Invalid Tab memory setting"); s.tabMemory=memory; }
    if(schema>=20) {
        auto emoji=r.u8(),full=r.u8();
        require(emoji<=1 && full<=1,"Invalid display preferences");
        s.emojiCandidates=emoji; s.shuangpinFullPinyin=full;
    }
    if(schema>=22) {
        auto automatic=r.u8(),reading=r.u8();
        require(automatic<=1 && reading<=1,"Invalid Wubi or reading preference");
        s.wubiAutoCommit=automatic; s.candidateReadingHint=reading;
    }
    r.end(); require(s.mode<=1 && s.dictionary<=1 && s.scheme<=7 && !(s.flags&~(schema>=14?127:schema>=7?63:schema>=6?31:15)) && (s.flags&80)!=80 &&
        s.pageKeys<=(schema>=16?4:3) && s.completionKey<=1 && s.pageSize>=3 && s.pageSize<=9,"Invalid state values");
    normalizeInputSettings(s);
    if(schema<7) s.flags|=32; // Older installations inherit the enabled default.
    return s;
}
void EngineClient::disconnect() { if(fd_>=0) ::close(fd_); fd_=-1; ++generation_; }
bool EngineClient::connect(const std::string &path) {
    disconnect(); sockaddr_un address{}; if(path.size()>=sizeof(address.sun_path)) return false;
    struct stat st{}; if(lstat(path.c_str(),&st) || !S_ISSOCK(st.st_mode) || st.st_uid!=getuid() || (st.st_mode&0077)) return false;
    fd_=socket(AF_UNIX,SOCK_STREAM,0); if(fd_<0) return false;
    fcntl(fd_,F_SETFD,FD_CLOEXEC); fcntl(fd_,F_SETFL,O_NONBLOCK);
    int enabled=1; setsockopt(fd_,SOL_SOCKET,SO_NOSIGPIPE,&enabled,sizeof(enabled));
    address.sun_family=AF_UNIX; address.sun_len=sizeof(address); memcpy(address.sun_path,path.c_str(),path.size()+1);
    if(::connect(fd_,reinterpret_cast<sockaddr *>(&address),sizeof(address))!=0) { disconnect(); return false; }
    try { transact(5,{}); return true; } catch(...) { disconnect(); return false; }
}
static void transfer(int fd, uint8_t *data, size_t size, bool sending,
                     std::chrono::steady_clock::time_point deadline) {
    while(size) {
        auto now=std::chrono::steady_clock::now(); require(now<deadline,"Engine request timed out");
        auto wait=std::chrono::duration_cast<std::chrono::milliseconds>(deadline-now).count();
        pollfd p{fd,short(sending?POLLOUT:POLLIN),0}; int n=::poll(&p,1,int(std::max<int64_t>(1,wait)));
        if(n<0 && errno==EINTR) continue;
        require(n>0 && !(p.revents&(POLLERR|POLLNVAL)),"Engine connection unavailable");
        auto count = sending ? ::send(fd,data,size,0) : ::recv(fd,data,size,0);
        if(count<0 && (errno==EINTR || errno==EAGAIN)) continue;
        require(count>0,"Engine disconnected"); data+=count; size-=size_t(count);
    }
}
Bytes EngineClient::transact(uint16_t type,const Bytes &payload,int timeoutMs, bool keepGeneration) {
    require(fd_>=0,"Engine is not ready");
    try {
        uint64_t id=++request_;
        if(type!=12 && type!=17 && !keepGeneration) ++generation_;
        uint64_t generation=generation_; Writer w;
        w.u32(0x4d495343); w.u16(1); w.u16(0); w.u16(type); w.u16(0); w.u32(0);
        w.u64(id); w.u64(1); w.u64(generation); w.u32(uint32_t(payload.size()));
        w.data.insert(w.data.end(),payload.begin(),payload.end());
        auto deadline=std::chrono::steady_clock::now()+std::chrono::milliseconds(timeoutMs);
        transfer(fd_,w.data.data(),w.data.size(),true,deadline);
        Bytes head(44); transfer(fd_,head.data(),head.size(),false,deadline); Reader r(head);
        require(r.u32()==0x4d495343 && r.u16()==1 && r.u16()==0,"Invalid IPC header"); auto kind=r.u16();
        require(r.u16()==0,"Invalid IPC header flags"); auto flags=r.u32();
        require(flags==1 || flags==3,"Invalid IPC response flags");
        require(r.u64()==id && r.u64()==1 && r.u64()==generation,"Stale IPC response");
        size_t n=r.u32(); require(n<=maxPayload,"IPC response too large"); Bytes reply(n);
        transfer(fd_,reply.data(),reply.size(),false,deadline);
        if(flags&2) { Reader e(reply); require(e.schema()==1,"Invalid engine error"); e.u32(); throw std::runtime_error(e.string()); }
        require(kind==((type==10 || type==17 || type==18 || type==19)?11:type),"Unexpected IPC response");
        return reply;
    } catch(...) { disconnect(); throw; }
}
void EngineClient::active(bool v) { Writer w; w.schema(); w.u8(v); transact(8,w.data); }
void EngineClient::reset() { transact(7,{}); }
void EngineClient::surrounding(const std::string &s,int32_t c,bool reported) {
    require(reported || (s.empty() && c==0),"Unavailable surrounding text must be empty");
    Writer w;w.schema(reported?1:2);w.u32(uint32_t(c));w.string(s);
    if(!reported) w.u8(0);
    transact(9,w.data);
}
Result EngineClient::key(const Key &k, bool cursorOnly) {
    try { return decodeResult(transact(10,encodeKey(k),1000,cursorOnly)); } catch(...) { disconnect();throw; }
}
Result EngineClient::poll() {
    try { return decodeResult(transact(17,{})); } catch(...) { disconnect();throw; }
}
State EngineClient::state(bool includeCustomPhrases) {
    Writer request;
    if(!includeCustomPhrases) { request.schema();request.u8(0); }
    try { return decodeState(transact(12,request.data)); } catch(...) { disconnect();throw; }
}
Result EngineClient::removeCandidate(int32_t index,const std::string &query,const Candidate &expected) {
    Writer w; w.schema(); w.u32(uint32_t(index)); w.string(query); w.string(expected.text); w.string(expected.comment);
    try { return decodeResult(transact(18,w.data)); } catch(...) { disconnect();throw; }
}
Result EngineClient::candidateAction(uint64_t revision,int32_t page,int32_t index,bool remove,
    const std::string &query,const Candidate &expected) {
    require(revision && page>=0 && index>=-1 && index<9 &&
        (index!=-1 || (page==0 && !remove && !expected.text.empty() && expected.comment.empty())),
        "Invalid candidate action");
    Writer w; w.schema(); w.u64(revision); w.u32(uint32_t(page)); w.u32(uint32_t(index)); w.u8(remove);
    w.string(query); w.string(expected.text); w.string(expected.comment);
    try { return decodeResult(transact(19,w.data)); } catch(...) { disconnect();throw; }
}
void EngineClient::setState(const State &s) {
    auto payload=encodeState(s);
    // A full phrase list can exceed 12 MiB and its JSON/database write can
    // take over a second. Allow bounded bulk saves without extending key,
    // polling or ordinary settings deadlines.
    transact(13,payload,payload.size()>1024*1024?5000:1000);
}
void EngineClient::clearLearning() { transact(16,{}); }
UserWordImportResult decodeUserWordImportResult(const Bytes &data) {
    Reader r(data); require(r.schema()==1,"Invalid import result schema");
    UserWordImportResult result{r.u32(),r.u32()}; r.end();
    require(result.entries<=INT32_MAX && result.imported<=result.entries,"Invalid import counts");
    return result;
}
UserWordImportResult EngineClient::wordFileOperation(uint16_t type, const std::string &path, int timeoutMs) {
    require(!path.empty() && path.front()=='/' && path.find('\0')==std::string::npos,"Invalid learned-word file path");
    Writer w; w.schema(); w.string(path);
    // Bulk import has its own deadline; normal keystrokes remain bounded to 1 s.
    try { return decodeUserWordImportResult(transact(type,w.data,timeoutMs)); }
    catch(...) { disconnect(); throw; }
}
UserWordImportResult EngineClient::importUserWords(const std::string &path) {
    return wordFileOperation(20,path,10000);
}
uint32_t EngineClient::exportUserWords(const std::string &path) {
    return wordFileOperation(21,path,60000).imported;
}
uint32_t EngineClient::forgetUserWords(const std::string &path) {
    return wordFileOperation(22,path,60000).imported;
}
}
