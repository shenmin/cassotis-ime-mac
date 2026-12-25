# Third-party notices

Cassotis IME - 言泉输入法 for macOS is a Free Pascal and Objective-C++ port of [Cassotis IME](https://github.com/shenmin/cassotis-ime) and [Cassotis IME for Linux](https://github.com/shenmin/cassotis-ime-linux), developed by Shen Min and the Cassotis contributors. Application source is distributed under GPL-3.0; see [LICENSE](LICENSE). The engine and dictionaries follow the Windows / Cassotis Lexicon v2.7.0 releases. Model and schema hashes are recorded in `data/runtime-assets.sha256`; lexicon input hashes are in `data/lexicon-inputs.json`.

The shared [Cassotis Lexicon](https://github.com/shenmin/cassotis-lexicon) declares CC BY-SA 4.0. The bundled databases are a schema 24 SQLite conversion of the upstream generated text assets, including their derived indexes and language-model tables. The THUOCL specialist vocabulary retains its own license in `third_party/lexicon/THUOCL-LICENSE.txt`. Classical poetry texts supplied by chinese-poetry retain their MIT notice in `third_party/lexicon/CHINESE-POETRY-LICENSE.txt`. Attribution, source manifests and the full CC BY-SA 4.0 license are in `third_party/lexicon/` and in the installed app's `Contents/Resources/licenses/lexicon/`.

Traditional/simplified character mappings use pinned OpenCC 1.1.9 dictionary tables (commit `556ed22496d650bd0b13b6c163be9814637970ae`), under Apache License 2.0. The generated table records each source checksum; `tools/build_traditional_chars.py` reproduces it. See [OpenCC](https://github.com/BYVoid/OpenCC) and `third_party/opencc/LICENSE`; the application includes the license as `Contents/Resources/licenses/OpenCC.txt`.

Microsoft ONNX Runtime 1.20.1 is distributed under the MIT license. Its license and third-party notices are in `third_party/onnxruntime/`. The build fetches the official macOS arm64 release and verifies the pinned archive checksum. CPU inference uses the same deployed model files as the existing Cassotis projects.

The shared character language model was trained by the Cassotis project from separately licensed corpora; training documents are not redistributed. This single model serves sentence ranking, contextual words, phrase generation, Pinyin-constrained correction and Tab continuations. Its runtime manifest remains beside the ONNX file. Continued training and dictionary conversation frequencies use LCCC-large (Wang et al., “A Large-Scale Chinese Short-Text Conversation Dataset”, NLPCC 2020), from [CDial-GPT](https://github.com/thu-coai/CDial-GPT), under MIT; see `third_party/lexicon/LCCC-LICENSE.txt`. No conversation utterances are redistributed.

The character model uses the architecture and training code of nc-GPT (Apache-2.0). For v2.9.0, Qwen3.5-9B-Base (Apache-2.0) served as an offline teacher for sentence ranking and continuation. Distillation anchored the first four character positions to the previous model, and its weights were averaged equally with the new checkpoint. The distribution contains the resulting Cassotis character model. [nc-GPT](https://github.com/shenmin/nc-gpt) · [Qwen3.5-9B-Base](https://huggingface.co/Qwen/Qwen3.5-9B-Base) · [teacher license](https://huggingface.co/Qwen/Qwen3.5-9B-Base/blob/main/LICENSE).

English recognition uses a filtered subset of Alan Beale's public-domain 12Dicts, packaged by Kevin Atkinson, together with project-derived spelling frequency bands and compact letter-sequence tables. The generated `src/engine/nc_english_words.inc` retains its pinned source URL and SHA-256. It contains spellings and bands only, not corpus passages. See [the upstream word-list directory](https://github.com/en-wl/wordlist/tree/b22230cc5250887737fdefe9ca4c9d9d01230eaa/alt12dicts) and `third_party/english/NOTICE`.

Free Pascal's runtime library uses its upstream license with the static-linking exception; using it does not change the application's license. Apple's system frameworks and SQLite are supplied by macOS and are not redistributed here.

The benchmark text is from the developer's own novel, *Elegance in Timelessness* / 《永恒的舞动》. Benchmark corpora and their associated source documents are not distributed with the source code or installed application.

## Wubi 86 code table

The Wubi/Pinyin scheme uses a separate table built by Cassotis Lexicon from SUN Haifeng’s Wubi 86 tables. These tables use the BSD 3-Clause License. The application includes the notice in `Contents/Resources/licenses/Wubi-Haifeng.txt`. [Source tables](https://github.com/mike-fabian/ibus-table-chinese/tree/e0dd8bfdff9e0d2194c8e57f1ded606fb53e29c1/tables/wubi-haifeng) · [License](third_party/wubi_haifeng/LICENSE)

## Stroke and component input

The simplified stroke data adapts Wiktionary contributions under CC BY-SA 4.0. Traditional stroke data comes from CNS11643 under the Open Government Data License, version 1.0. The component data adapts kfcd/chaizi under CC BY 3.0. The app includes [attribution and modifications](third_party/shape_input/NOTICE.txt) and the [component license](third_party/shape_input/CHAIZI-LICENSE.txt) in `Contents/Resources/licenses/shape_input/`.

## Emoji suggestions

The simplified and traditional mappings use Unicode CLDR release 49 annotations and emoji data. See the [data notice](third_party/emoji/NOTICE.txt) and the [Unicode License v3](third_party/emoji/UNICODE-LICENSE.txt). Both files ship in `Contents/Resources/licenses/emoji/`.

## Candidate theme illustrations

The five illustrations in `resources/skins` (新茗, 花信, 月岭, 晴帆 and 鎏金) come from [Cassotis IME](https://github.com/shenmin/cassotis-ime/blob/v2.13.0/THIRD_PARTY.md). They were generated for the project with GPT-6.3-Astra and are distributed under the project’s GPL-3.0 license.
