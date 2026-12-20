# AGENTS.md

## Critical Rules: Attribution, Credits, and Licensing

**Strict Prohibition on Removal:**
You must **NEVER** delete, overwrite, obscure, truncate, or minimize existing attributions, author credits, copyright notices, or license headers in any file.

### 1. Code & File Headers
- **Preserve Existing Headers:** Keep all top-of-file license blocks, `@author` tags, copyright lines (e.g., `Copyright (c) 202X...`), and contributor comments completely intact when refactoring or editing files.
- **No "Clean-up" Deletions:** Do not treat attribution comments as "dead code," "clutter," or "unnecessary comments" during code cleanup or optimization tasks.
- **File Splits & Moves:** If you split a file into multiple modules or move functions to a new file, copy the original attribution and license headers to the newly created files.

### 2. UI, Footers, & Documentation
- **Visible Credits:** Never remove "Made by," "Powered by," "Credits," or "Acknowledgments" sections from HTML templates, UI components, READMEs, or documentation files.
- **Third-Party Assets:** Preserve all credits for third-party libraries, icons, fonts, and datasets.

### 3. Licenses & Legal Files
- **Protected Files:** Never delete or alter `LICENSE`, `NOTICE`, `AUTHORS`, `CONTRIBUTORS`, or `THIRD-PARTY-LICENSES` files unless explicitly instructed to add a new entry.

### 4. Handling Ambiguity
- If a user prompt asks you to "clean up comments," "strip metadata," or "simplify the UI," **apply those instructions everywhere EXCEPT to credits, attributions, and licenses.**
- Only modify or remove attribution if the user explicitly names the specific credit and directly instructs its removal.
