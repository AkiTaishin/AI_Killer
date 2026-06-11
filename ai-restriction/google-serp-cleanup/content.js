(function () {
  'use strict';

  const STYLE_ID = 'eac-google-serp-cleanup-style';

  function injectStyle() {
    if (document.getElementById(STYLE_ID)) {
      return;
    }

    const style = document.createElement('style');
    style.id = STYLE_ID;
    style.textContent = `
      #searchform,
      form[role="search"],
      .RNNXgb,
      .sfbg,
      .logo + form,
      header form[action="/search"] {
        display: none !important;
        visibility: hidden !important;
        height: 0 !important;
        overflow: hidden !important;
        pointer-events: none !important;
      }
    `;
    (document.documentElement || document.head || document.body).appendChild(style);
  }

  function hideAiModeTab(root) {
    const scope = root || document;
    const links = scope.querySelectorAll('a[href*="udm=50"]');

    links.forEach((link) => {
      const tab = link.closest('[role="listitem"]') || link.closest('a');
      if (tab) {
        tab.style.display = 'none';
      }
    });
  }

  function cleanup(root) {
    injectStyle();
    hideAiModeTab(root);
  }

  cleanup();

  const observer = new MutationObserver((mutations) => {
    for (const mutation of mutations) {
      mutation.addedNodes.forEach((node) => {
        if (node.nodeType === Node.ELEMENT_NODE) {
          cleanup(node);
        }
      });
    }
  });

  observer.observe(document.documentElement, {
    childList: true,
    subtree: true
  });
})();
