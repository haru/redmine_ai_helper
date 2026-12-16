import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { loadScript } from "../support/load_script.js";
import { loadScriptAndFireDOMContentLoaded } from "../support/dom_content_loaded.js";
import { createJstEditor } from "../support/jst_editor.js";

// --- T019: Characterization tests for wiki/_textarea_overlay.html.erb extraction ---

describe("initializeWikiCompletion (from wiki/_textarea_overlay.html.erb)", () => {
  let container;
  let autoCompletionMock;
  let cleanup;
  // Nodes built by createWikiFormDOM; removed in afterEach so a failing
  // assertion cannot leave its editor behind for the next test.
  let jstNodes = [];

  function createWikiDOM() {
    const parent = document.createElement("div");
    const textarea = document.createElement("textarea");
    textarea.id = "content_text";
    parent.appendChild(textarea);

    const checkboxContainer = document.createElement("div");
    checkboxContainer.id = "ai-helper-wiki-checkbox-container";
    parent.appendChild(checkboxContainer);

    document.body.appendChild(parent);
    return { parent, textarea, checkboxContainer };
  }

  /**
   * Builds the DOM the way Redmine renders the wiki edit form
   * (app/views/wiki/edit.html.erb lines 15-16): the content textarea sits in
   * `div.box.tabular` inside `form#wiki_form`, and Redmine's jsToolBar wraps
   * it in `div.jstBlock` (see support/jst_editor.js). The AI Helper checkbox
   * container is rendered by a layout hook outside the form, so the script
   * has to move it.
   * @param {object} options
   * @param {boolean} options.withToolbar false builds the form of text format "none" (no jsToolBar)
   * @returns {object} the created elements; `block`, `editor` and `preview` exist only with the toolbar
   */
  function createWikiFormDOM({ withToolbar = true } = {}) {
    const form = document.createElement("form");
    form.id = "wiki_form";
    const box = document.createElement("div");
    box.className = "box tabular";

    let jst = null;
    let textarea;
    if (withToolbar) {
      jst = createJstEditor("content_text");
      textarea = jst.textarea;
      box.appendChild(jst.block);
    } else {
      textarea = document.createElement("textarea");
      textarea.id = "content_text";
      box.appendChild(textarea);
    }
    box.appendChild(document.createElement("p"));
    form.appendChild(box);

    const checkboxContainer = document.createElement("div");
    checkboxContainer.id = "ai-helper-wiki-checkbox-container";
    checkboxContainer.style.display = "none";

    document.body.appendChild(form);
    document.body.appendChild(checkboxContainer);
    jstNodes.push(form, checkboxContainer);
    return { form, box, textarea, checkboxContainer, ...jst };
  }

  beforeEach(async () => {
    // Loaded by _html_header.html.erb before the autocompletion scripts
    await loadScript("assets/javascripts/shared/ai_helper_editor_controls");
    autoCompletionMock = vi.fn();
    vi.stubGlobal("AiHelperAutoCompletion", autoCompletionMock);

    container = document.createElement("div");
    container.id = "ai-helper-wiki-textarea-overlay";
    container.dataset.config = JSON.stringify({
      endpoint: "/projects/test/ai_helper/suggest_wiki_completion",
      userId: "1",
      isSectionEdit: false,
      debounceDelay: 300,
      minLength: 5,
      suggestionColor: "#888888",
      labels: {
        commonToggleLabel: "Toggle",
        loading: "Loading...",
        noSuggestions: "No suggestions",
        acceptSuggestion: "Accept",
        dismiss: "Dismiss",
        enabledTooltip: "Enabled",
        disabledTooltip: "Disabled",
      },
    });
    document.body.appendChild(container);

    window.aiHelperWikiCompletionInitialized = false;
  });

  afterEach(() => {
    window.history.replaceState({}, "", "/");
    cleanup?.removeRegisteredListeners();
    cleanup = undefined;
    jstNodes.forEach((node) => node.remove());
    jstNodes = [];
    document
      .querySelectorAll(
        "#ai-helper-wiki-textarea-overlay, #content_text, #ai-helper-wiki-checkbox-container"
      )
      .forEach((el) => el.remove());
    vi.unstubAllGlobals();
    delete window.aiHelperInstances;
    delete window.aiHelperWikiCompletionInitialized;
    delete window.AiHelperEditorControls;
  });

  it("creates an AiHelperAutoCompletion instance for wiki textarea", async () => {
    autoCompletionMock.mockImplementation(function() { this.init = vi.fn(); });
    const dom = createWikiDOM();
    cleanup = await loadScriptAndFireDOMContentLoaded("assets/javascripts/autocompletion/ai_helper_wiki_autocompletion");

    expect(autoCompletionMock).toHaveBeenCalledTimes(1);
    const callArgs = autoCompletionMock.mock.calls[0];
    expect(callArgs[0].id).toBe("content_text");
    expect(callArgs[1].contextType).toBe("wiki");
    expect(callArgs[1].userId).toBe("1");
    expect(callArgs[1].debounceDelay).toBe(300);
    expect(callArgs[1].minLength).toBe(5);
    expect(callArgs[1].suggestionColor).toBe("#888888");
    expect(callArgs[1].labels.commonToggleLabel).toBe("Toggle");

    dom.parent.remove();
  });

  it("does not reinitialize if aiHelperWikiCompletionInitialized is true", async () => {
    const dom = createWikiDOM();
    window.aiHelperWikiCompletionInitialized = true;
    cleanup = await loadScriptAndFireDOMContentLoaded("assets/javascripts/autocompletion/ai_helper_wiki_autocompletion");

    expect(autoCompletionMock).not.toHaveBeenCalled();
    dom.parent.remove();
  });

  it("stores wikiAutoCompletion on window.aiHelperInstances", async () => {
    const mockInstance = { init: vi.fn(), clearSuggestion: vi.fn() };
    autoCompletionMock.mockImplementation(function() { return mockInstance; });

    const dom = createWikiDOM();
    cleanup = await loadScriptAndFireDOMContentLoaded("assets/javascripts/autocompletion/ai_helper_wiki_autocompletion");

    expect(window.aiHelperInstances.wikiAutoCompletion).toBe(mockInstance);
    dom.parent.remove();
  });

  it("moves the checkbox container right after the textarea when there is no wiki toolbar (FR-005)", async () => {
    autoCompletionMock.mockImplementation(function() { this.init = vi.fn(); });
    const dom = createWikiFormDOM({ withToolbar: false });
    expect(dom.textarea.nextElementSibling.tagName).toBe("P");
    cleanup = await loadScriptAndFireDOMContentLoaded("assets/javascripts/autocompletion/ai_helper_wiki_autocompletion");

    expect(dom.textarea.nextElementSibling).toBe(dom.checkboxContainer);
    expect(dom.checkboxContainer.style.display).toBe("block");
  });

  it("places the checkbox container after .jstBlock, not inside .jstEditor (issue #541)", async () => {
    autoCompletionMock.mockImplementation(function() { this.init = vi.fn(); });
    const dom = createWikiFormDOM();
    cleanup = await loadScriptAndFireDOMContentLoaded("assets/javascripts/autocompletion/ai_helper_wiki_autocompletion");

    expect(dom.block.nextElementSibling).toBe(dom.checkboxContainer);
    expect(dom.editor.contains(dom.checkboxContainer)).toBe(false);
    expect(dom.checkboxContainer.style.display).toBe("block");
  });

  it("passes config.endpoint to AiHelperAutoCompletion unchanged, whatever the page URL is", async () => {
    autoCompletionMock.mockImplementation(function() { this.init = vi.fn(); });
    const endpoint = "/redmine/projects/p1/ai_helper/wiki/SomePage/suggest_completion";
    container.dataset.config = JSON.stringify({
      ...JSON.parse(container.dataset.config),
      endpoint,
    });
    window.history.replaceState({}, "", "/projects/other/projects/p1/wiki/OtherPage/edit");
    const dom = createWikiDOM();
    cleanup = await loadScriptAndFireDOMContentLoaded("assets/javascripts/autocompletion/ai_helper_wiki_autocompletion");

    expect(autoCompletionMock).toHaveBeenCalledTimes(1);
    expect(autoCompletionMock.mock.calls[0][1].endpoint).toBe(endpoint);
    dom.parent.remove();
  });

  it.each([
    ["missing", undefined],
    ["empty", ""],
  ])("throws naming endpoint when config.endpoint is %s", async (_label, endpoint) => {
    const config = { ...JSON.parse(container.dataset.config) };
    delete config.endpoint;
    if (endpoint !== undefined) {config.endpoint = endpoint;}
    container.dataset.config = JSON.stringify(config);
    const dom = createWikiDOM();

    await expect(
      loadScriptAndFireDOMContentLoaded("assets/javascripts/autocompletion/ai_helper_wiki_autocompletion"),
    ).rejects.toThrow(/endpoint/);

    expect(autoCompletionMock).not.toHaveBeenCalled();
    dom.parent.remove();
  });

  it("keeps the request contract: customRequestData body and the other options", async () => {
    autoCompletionMock.mockImplementation(function() { this.init = vi.fn(); });
    container.dataset.config = JSON.stringify({
      ...JSON.parse(container.dataset.config),
      isSectionEdit: true,
    });
    const dom = createWikiDOM();
    cleanup = await loadScriptAndFireDOMContentLoaded("assets/javascripts/autocompletion/ai_helper_wiki_autocompletion");

    const options = autoCompletionMock.mock.calls[0][1];
    expect(options.customRequestData("abc", 2)).toEqual({
      text: "abc",
      cursor_position: 2,
      context_type: "wiki",
      is_section_edit: true,
    });
    dom.parent.remove();
  });

  it("does nothing when container element does not exist", async () => {
    container.remove();
    cleanup = await loadScriptAndFireDOMContentLoaded("assets/javascripts/autocompletion/ai_helper_wiki_autocompletion");

    expect(autoCompletionMock).not.toHaveBeenCalled();
  });

  it("does nothing when textarea does not exist", async () => {
    cleanup = await loadScriptAndFireDOMContentLoaded("assets/javascripts/autocompletion/ai_helper_wiki_autocompletion");

    expect(autoCompletionMock).not.toHaveBeenCalled();
  });

  it("does nothing when AiHelperAutoCompletion is undefined", async () => {
    vi.unstubAllGlobals();
    const dom = createWikiDOM();
    cleanup = await loadScriptAndFireDOMContentLoaded("assets/javascripts/autocompletion/ai_helper_wiki_autocompletion");

    expect(window.aiHelperWikiCompletionInitialized).toBe(true);
    dom.parent.remove();
  });
});

describe("initializeWikiTextareaTypoChecker (from wiki/_textarea_overlay.html.erb)", () => {
  let container;
  let cleanup;

  function createWikiTypoDOM() {
    const parent = document.createElement("div");
    parent.style.position = "relative";
    const textarea = document.createElement("textarea");
    textarea.id = "content_text";
    parent.appendChild(textarea);

    const button = document.createElement("button");
    button.id = "ai-helper-typo-check-wiki-btn";
    parent.appendChild(button);

    const controlPanel = document.createElement("div");
    controlPanel.id = "ai-helper-typo-control-panel-wiki";
    const applyAllBtn = document.createElement("button");
    applyAllBtn.className = "ai-helper-typo-apply-all-btn";
    controlPanel.appendChild(applyAllBtn);
    const closeBtn = document.createElement("button");
    closeBtn.className = "ai-helper-typo-close-btn";
    controlPanel.appendChild(closeBtn);
    parent.appendChild(controlPanel);

    const acceptTemplate = document.createElement("span");
    acceptTemplate.className = "ai-helper-typo-accept-btn-template";
    acceptTemplate.innerHTML = "✓";
    document.body.appendChild(acceptTemplate);
    const rejectTemplate = document.createElement("span");
    rejectTemplate.className = "ai-helper-typo-reject-btn-template";
    rejectTemplate.innerHTML = "✗";
    document.body.appendChild(rejectTemplate);

    const meta = document.createElement("meta");
    meta.name = "csrf-token";
    meta.content = "test-csrf-token";
    document.head.appendChild(meta);

    document.body.appendChild(parent);
    return { parent, textarea, button };
  }

  beforeEach(async () => {
    await loadScript("assets/javascripts/typo_checker/ai_helper_typo_checker");

    container = document.createElement("div");
    container.id = "ai-helper-wiki-typo-overlay";
    container.dataset.config = JSON.stringify({
      endpoint: "/projects/test/ai_helper/check_typos",
      labels: {
        checkButton: "Check",
        checking: "Checking...",
        noSuggestions: "No typos",
        errorOccurred: "Error",
        correctionTooltip: "Correction",
        acceptSuggestion: "Accept",
        dismissSuggestion: "Reject",
        applyFailed: "Failed",
        suggestionsTitle: "Suggestions",
        acceptAll: "Accept All",
        dismissAll: "Dismiss All",
      },
    });
    document.body.appendChild(container);
  });

  afterEach(() => {
    cleanup?.removeRegisteredListeners();
    cleanup = undefined;
    document
      .querySelectorAll(
        "#ai-helper-wiki-typo-overlay, #ai-helper-wiki-textarea-overlay, #content_text, .ai-helper-typo-accept-btn-template, .ai-helper-typo-reject-btn-template, #ai-helper-typo-control-panel-wiki, meta[name=csrf-token]"
      )
      .forEach((el) => el.remove());
    delete window.aiHelperWikiCompletionInitialized;
  });

  it("creates a typo checker and binds the check button click", async () => {
    const dom = createWikiTypoDOM();
    cleanup = await loadScriptAndFireDOMContentLoaded("assets/javascripts/autocompletion/ai_helper_wiki_autocompletion");

    expect(dom.textarea.classList.contains("ai-helper-textarea-positioned")).toBe(true);
    dom.parent.remove();
  });

  it("does nothing when textarea does not exist", async () => {
    cleanup = await loadScriptAndFireDOMContentLoaded("assets/javascripts/autocompletion/ai_helper_wiki_autocompletion");

    // No error thrown
  });
});
