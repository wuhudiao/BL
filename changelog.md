## 更新内容

### 合并上游
- `03541b1` 修复 CI 里 BoringSSL 的 bindgen sysroot 参数
- `15df4f0` / `c8a5a78`：`err!` 报错路径格式化为 AOSP keystore2 路径（`db.rs → database.rs`、`global.rs → globals.rs`），分隔符对齐 `{file}:{line}: {msg}`

### 适配
- 本地 `setup_cargo_config.py` 的 `--remap-path-prefix` 会在 `err!` 之前改写 `file!()`，`aosp_source_path` 同步识别 remap 后的 `db.rs` / `global.rs` 名称
