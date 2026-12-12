/* Application form rules, shared by the browser (window.ApplyRules) and the server (require).
   One set of rules means the client and the server can never disagree. */
(function (root) {
  'use strict';

  const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

  /** Only http and https links are allowed. javascript:, data: and others are refused. */
  function isSafeUrl(text) {
    if (typeof text !== 'string' || text.length > 2048) return false;
    try {
      const url = new URL(text);
      return url.protocol === 'http:' || url.protocol === 'https:';
    } catch (error) {
      return false;
    }
  }

  const asText = (value) => (typeof value === 'string' ? value.trim() : '');

  /**
   * input = { name, email, portfolio_url, message }
   * returns { ok: boolean, errors: { field: message }, clean: { trimmed values } }
   * Rules: name 2-80 characters after trimming; email must match EMAIL (max 254);
   * portfolio_url optional but must be safe when given; message optional, max 1000 characters.
   */
  function validateApplication(input) {
    const data = input && typeof input === 'object' ? input : {};
    const clean = {
      name: asText(data.name),
      email: asText(data.email),
      portfolio_url: asText(data.portfolio_url),
      message: asText(data.message),
    };
    const errors = {};

    if (clean.name.length < 2 || clean.name.length > 80) {
      errors.name = 'Enter your full name (2 to 80 characters).';
    }
    if (!clean.email || clean.email.length > 254 || !EMAIL.test(clean.email)) {
      errors.email = 'Enter a valid email address.';
    }
    if (clean.portfolio_url && !isSafeUrl(clean.portfolio_url)) {
      errors.portfolio_url = 'Enter a link that starts with http:// or https://.';
    }
    if (clean.message.length > 1000) {
      errors.message = 'Keep your message under 1000 characters.';
    }

    return { ok: Object.keys(errors).length === 0, errors, clean };
  }

  const api = { isSafeUrl, validateApplication, EMAIL };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.ApplyRules = api;
})(this);
