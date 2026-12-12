/**
 * Model profile detail (copy dialog) and form (LLM-type-driven field
 * visibility, autofill prevention, connection test).
 * Extracted from ai_helper_model_profiles/_show.html.erb and _form.html.erb.
 */
const AiHelperModelProfile = (() => {
  /**
   * Wire up the "copy this profile" dialog on the model profile detail
   * view. Called fresh each time the detail view is (re-)loaded via AJAX
   * into the settings page's model tab.
   */
  function initShow() {
    const dialog = document.getElementById('copy-profile-dialog');
    if (!dialog) {return;}
    const config = JSON.parse(dialog.dataset.config || '{}');

    const copyBtn = document.getElementById('copy-model-profile-btn');
    const nameInput = document.getElementById('new-profile-name');
    const submitBtn = document.getElementById('copy-profile-submit');
    const cancelBtn = document.getElementById('copy-profile-cancel');
    const errorEl = document.getElementById('copy-profile-error');
    const csrfToken = document.querySelector('meta[name="csrf-token"]').content;

    copyBtn.addEventListener('click', function(e) {
      e.preventDefault();
      nameInput.value = '';
      errorEl.style.display = 'none';
      dialog.showModal();
      nameInput.focus();
    });

    nameInput.addEventListener('keydown', function(e) {
      if (e.key === 'Enter') {
        e.preventDefault();
        submitBtn.click();
      }
    });

    cancelBtn.addEventListener('click', function(e) {
      e.preventDefault();
      dialog.close();
    });

    submitBtn.addEventListener('click', function() {
      errorEl.style.display = 'none';
      const name = nameInput.value.trim();

      fetch(config.copyUrl, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
          'X-CSRF-Token': csrfToken
        },
        body: 'name=' + encodeURIComponent(name)
      })
        .then(function(response) {
          const contentType = response.headers.get('Content-Type') || '';
          if (contentType.includes('application/json')) {
            return response.json();
          }
          return response.text().then(function() {
            throw new Error(response.statusText || 'Server error');
          });
        })
        .then(function(data) {
          if (data.success) {
            window.location.href = config.redirectUrl;
          } else {
            errorEl.textContent = data.errors.join(', ');
            errorEl.style.display = 'block';
          }
        })
        .catch(function(error) {
          errorEl.textContent = error.message;
          errorEl.style.display = 'block';
        });
    });
  }

  /**
   * Remove surrounding whitespace from the max tokens field before its value is
   * sent, because the server rejects it. Other fields are left as typed.
   */
  function trimMaxTokens() {
    const input = document.getElementById('ai_helper_model_profile_max_tokens');
    if (input) {input.value = input.value.trim();}
  }

  /**
   * Prevent browser autofill from injecting saved credentials into sensitive
   * fields. The fields are rendered readonly so the browser skips them;
   * the readonly attribute is removed on the first user interaction.
   * @param {string[]} ids - IDs of the readonly-by-default inputs.
   */
  function clearReadonlyOnInteraction(ids) {
    ids.forEach(function(id) {
      const input = document.getElementById(id);
      if (input) {
        const clearReadonly = function() { input.removeAttribute('readonly'); };
        input.addEventListener('focus', clearReadonly);
        input.addEventListener('mousedown', clearReadonly);
      }
    });
  }

  /**
   * Wire up the model profile form: LLM-type-driven field visibility,
   * autofill-prevention on sensitive fields, and the connection test button.
   */
  function initForm() {
    const configContainer = document.getElementById('ai-helper-model-profile-form');
    if (!configContainer) {return;}
    const config = JSON.parse(configContainer.dataset.config || '{}');

    const llmTypeSelect = document.getElementById('ai_helper_model_profile_llm_type');

    /**
     * @param {string} selectValue - Selected `llm_type` value.
     * @returns {boolean} Whether the base URI field is required for this LLM type.
     */
    function isBaseUriRequired(selectValue) {
      return selectValue === config.compatibleType || selectValue === config.azureType;
    }

    /**
     * @param {HTMLElement|null} element - The element to show/hide, if it exists.
     * @param {boolean} visible - Whether the element should be visible.
     */
    function setVisible(element, visible) {
      if (element) {element.style.display = visible ? 'block' : 'none';}
    }

    /**
     * Show/hide the base URI, access key requirement, organization ID, and
     * prompt caching fields based on the currently selected LLM type.
     */
    function handleLlmTypeChange() {
      const selectedValue = llmTypeSelect.value;

      setVisible(document.getElementById('ai-helper-model-base-uri'), isBaseUriRequired(selectedValue));
      setVisible(document.getElementById('ai-helper-model-api-protocol'), selectedValue === config.compatibleType);
      setVisible(document.querySelector('#ai-helper-mode-access-key .required'), selectedValue !== config.compatibleType);
      setVisible(document.getElementById('ai-helper-model-organization-id'), selectedValue === config.openaiType);
      setVisible(document.getElementById('ai-helper-model-prompt-caching'), selectedValue === config.anthropicType);
    }

    if (llmTypeSelect) {
      llmTypeSelect.addEventListener('change', handleLlmTypeChange);
      // Trigger change event on page load
      handleLlmTypeChange();
    }

    clearReadonlyOnInteraction(['ai_helper_model_profile_organization_id', 'ai_helper_model_profile_access_key']);

    const profileForm = configContainer.closest('form');
    if (profileForm) {profileForm.addEventListener('submit', trimMaxTokens);}

    // Connection test button
    const testConnectionBtn = document.getElementById('ai-helper-test-connection-btn');
    const testConnectionResult = document.getElementById('ai-helper-test-connection-result');

    if (testConnectionBtn) {
      testConnectionBtn.addEventListener('click', function(event) {
        event.preventDefault();
        if (testConnectionBtn.dataset.loading) {return;}
        testConnectionBtn.dataset.loading = 'true';
        testConnectionBtn.disabled = true;
        testConnectionResult.textContent = '';
        testConnectionResult.className = '';

        trimMaxTokens();
        const form = testConnectionBtn.closest('form');
        const formData = new FormData(form);
        const idField = document.getElementById('id');
        if (idField) {
          formData.set('id', idField.value);
        }

        fetch(config.testConnectionUrl, {
          method: 'POST',
          headers: { 'X-CSRF-Token': document.querySelector('meta[name="csrf-token"]').content },
          body: formData
        })
          .then(function(response) {
            const contentType = response.headers.get('Content-Type') || '';
            if (!contentType.includes('application/json')) {
              return response.text().then(function() {
                return { success: false, error: config.testConnectionFailedLabel };
              });
            }
            return response.json();
          })
          .then(function(data) {
            if (data.success) {
              testConnectionResult.textContent = config.testConnectionSuccessLabel;
              testConnectionResult.className = 'ai-helper-connection-success';
            } else {
              testConnectionResult.textContent = config.testConnectionFailedLabel + (data.error ? ': ' + data.error : '');
              testConnectionResult.className = 'ai-helper-connection-failure';
            }
          })
          .catch(function(error) {
            testConnectionResult.textContent = config.testConnectionFailedLabel + ': ' + error.message;
            testConnectionResult.className = 'ai-helper-connection-failure';
          })
          .finally(function() {
            delete testConnectionBtn.dataset.loading;
            testConnectionBtn.disabled = false;
          });
      });

      // Auto-clear result when any form field changes
      const form = testConnectionBtn.closest('form');
      if (form) {
        form.querySelectorAll('input, select, textarea').forEach(function(field) {
          field.addEventListener('input', function() { testConnectionResult.textContent = ''; });
          field.addEventListener('change', function() { testConnectionResult.textContent = ''; });
        });
      }
    }
  }

  return { initShow, initForm };
})();

window.AiHelperModelProfile = AiHelperModelProfile;

document.addEventListener('DOMContentLoaded', function() {
  AiHelperModelProfile.initForm();
});
