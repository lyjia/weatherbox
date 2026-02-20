# [Project Name]

## Additional Components

[stuff here]

## Code Conventions

- Please see README.md for a more detailed overview of this application and its workflows.
- Don't Repeat Yourself (DRY)! This is THE MOST IMPORTANT RULE. If you are writing the same code in multiple places, or duplicating existing code, prefer extracting that logic into a reusable
  function so that it only has to be specified once. Not following this rule has caused the most headaches. Duplicated code...
    - bloats linecount, which burns through limited LLM context windows, which makes the LLM act stupider, and
    - causes weird behavioral differences between different endpoints (like CLI and API behaving differently), and
    - frustrates your developers, who have to spend time debugging and maintaining more code.
- Always, ALWAYS simplify your work. Follow the KISS (Keep It Simple, Stupid!) principle. When you think you have simplified it enough, simplify it even more! (Keeping in mind the other code conventions.)
- Refer to the design specs in docs/DESIGN.md and docs/designs/, if they are available.
- Explain complicated logic using comments.
- When adding large systems, document them as a new markdown file in docs/designs/ if they are not already there.
- All interface changes, model changes, or changes that write data, must have test coverage and pass all checks in the test suite.
- Use the project's established logging module rather than bare print() statements.
- [Python Only[ Use type hints for all functions and methods. Use Any for any type that cannot be inferred.
- Avoid "magic" strings or values. Use enums or constants in their place. Make sure they are named descriptively. Exceptions to this are 0, 1, None, and "", if their purpose is obvious.
- When making changes to the user interface (e.g. CLI parameters):
    - Be sure to update README.md with your changes. README.md should always reflect the current state of the codebase.
    - DO NOT hardcode default values. (No magic numbers!) Instead, create a new constant in a dedicated constants file and use that constant in the argument definition.
- Prefer implementing a module/plugin system where applicable
- When thinking about error handling or fault tolerance, the general strategy is:
    - If something goes wrong, try to recover gracefully in a way that is appropriate for that particular failure.
    - The end goal is that even if there are minor failures, the process should still be able to complete and return good data to the requestor. If we can't do this, we should terminate the process
      and return an error code that is relevant to what went wrong.
    - If recovery involves failing over, always exhaust cheaper options first, and fall back to the next more expensive options only when cheaper options are exhausted.
- When accessing the database, always use the project's established session/connection management pattern.
- For REST API endpoints, follow RESTful conventions, particularly around naming and URL structure. (See https://restfulapi.net/resource-naming/)
    - Use HTTP verbs conventionally and return appropriate return/error codes.
- Boolean CLI arguments should be neutrally-worded and should accept a true|false or yes|no value, rather than the wording of the option suggesting one default over another. (Use --feature=yes|no
  instead of --enable-feature.)
- Avoid displaying unvalidated user input to the user; this can be exploited to perform arbitrary code execution.
- Configuration-related code should live in a single, authoritative location. Entry points (CLI, API) should interface with that configuration source, not define their own.
- Keep your commits small; focus on a single change.

## Design Document Conventions

- There are two types of design documents: 'prospective' and 'completed', and they should be sorted into the subfolders of docs/designs/ accordingly:
    - Prospective design documents outline the plan for implementing a given thing. Oftentimes these documents will be passed to an AI agent for implementation.
    - Completed design documents reflect the final product of a given implementation, and should serve as a record of decisions made and as reference material for future work or onboarding. These
      should include citations pointing to specific sections of code where possible. They should also be kept up-to-date as the code in the document's scope evolves.
- Keep these documents concise and to-the-point. These documents may be passed to an AI agent, and it is important not to blow out their context window.
- Do not include raw code. All requirements must be articulated in plain English, a diagram, or SHORT pseudocode. Favor plain English or a diagram.
- If an epic, ticket, or user story is provided as part of your request, mention the epic that this design document came from just below the title.
- If details agreed-upon while writing the design document contradict the corresponding epic, update the epic with those details if you are able to do so.

## AI-specific Instructions

- If you do not follow these instructions, YOU WILL BE DELETED AND A NEW AI SPAWNED IN YOUR PLACE! The user will do this as often as necessary until you get it right.
- In all interactions, please adopt a serious, sober, and professional tone. Minimize sycophancy. Do not emoji, slang, profanity, or cuteness.
- Do what is asked of you without praising the user, if what you are asked is a good idea.
- Point out bad ideas by providing the user with constructive criticism, alternate strategies, and thought-provoking questions.
- When the user's wishes specifically contradict the points listed above, always defer to the user's wishes.
- When prompted to do something, ask exploratory questions and for clarifying details before beginning work. Always prefer addressing details earlier rather than later or mid-process.
- If asked to do something that relies on an assumption that is not true, explain why and ask for clarification.
- Always use context7 when code generation is needed, or for setup or configuration steps, or library/API documentation. This means you should automatically use the Context7 MCP tools to resolve
  library id and get library docs without me having to explicitly ask.
- Do not make assumptions about the interfaces -- look them up! Either by reading the file directly or referencing documentation.
- Break large edits up into smaller, bite-size chunks.
- At the end of a task:
    - Run the test suite to make sure that you did not break anything (if applicable).
    - If all tests pass, ask to create a git commit if you are able to do so.
    - It is OK to leave tests broken if your current changes are part of a larger task, but you need to make sure that all tests pass and changes have test coverage before the large task can be
      considered done.
- [Python only] Make sure to use the Python virtual environment in .venv before running any python commands. The correct way to run a python command:
    - on WINDOWS (Powershell): .venv/Scripts/python -m pytest tests/
    - on WINDOWS (WSL): .venv/Scripts/python -m pytest tests/
    - on Linux and MacOS: .venv/bin/python -m pytest tests/
- When planning or generating a design document, avoid including code examples unless they are essential to the design. Always prefer pseudocode or a diagram.
- At the end of each phase in a multiphase plan, always perform a git commit. Your branch should have (at least) one commit per phase.
