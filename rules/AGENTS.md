# shunt-os Coding & Token-Efficiency Standards

Apply these rules across every coding session:

1. **Google Style Guide Bar**: All new and modified code must adhere to the
   official Google Style Guide for its language (Python, C++, TypeScript,
   JavaScript, Go, Rust, Java, Shell, C#, HTML/CSS, JSON, Markdown, Objective-C,
   Haskell, Common Lisp, R, Verilog, Vimscript, XML). When an established local
   convention in the target repository conflicts with a Google rule, prefer
   local consistency and note the divergence.
2. **Interpretability & File Size**: Keep files modular, readable for human
   reviewers, and under `350` lines (`SHUNT_OS_MIN_LINES`) whenever practical.
3. **Deterministic Verification**: All direct file writes and edits are checked
   automatically by the `shunt-os` `PostToolUse` hook (`style-check --fix`). If
   deterministic violations are reported, fix all of them before completing your
   turn.
4. **Token-Saving Delegation**:
   - Use the `bulk-reader` skill for files over `350` lines or multi-file
     summaries instead of dumping large files into primary context.
   - Use the `code-writer` skill for boilerplate generation matching reference
     files (grounded in bundled Google Markdown style guides + deterministic
     repair loop).
   - Use the `code-review` skill for two-stage deterministic + semantic Google
     Style Guide reviews.
