(function () {
  const escapeHTML = value => value.replace(/[&<>\"]/g, character => ({'&':'&amp;','<':'&lt;','>':'&gt;','\"':'&quot;'}[character]));

  document.querySelectorAll('pre code[class*="language-"]').forEach(block => {
    if (window.hljs) { try { window.hljs.highlightElement(block); } catch (_) {} }
  });

  document.querySelectorAll('[data-tex]').forEach(node => {
    if (!window.katex) return;
    try { window.katex.render(node.dataset.tex, node, {displayMode: node.classList.contains('math-display'), throwOnError: false, trust: false, strict: 'warn'}); }
    catch (error) { node.classList.add('math-error'); node.textContent = String(error); }
  });

  const diagrams = [...document.querySelectorAll('.mermaid')];
  if (window.mermaid && diagrams.length) {
    window.mermaid.initialize({startOnLoad:false, securityLevel:'strict', theme: matchMedia('(prefers-color-scheme:dark)').matches ? 'dark' : 'default'});
    const observer = new IntersectionObserver(entries => entries.forEach(async entry => {
      if (!entry.isIntersecting || entry.target.dataset.rendered) return;
      const node = entry.target; node.dataset.rendered = 'true';
      try {
        const source = node.dataset.source || '';
        const id = 'diagram-' + Math.random().toString(36).slice(2);
        const result = await window.mermaid.render(id, source);
        node.innerHTML = result.svg;
      } catch (error) { node.innerHTML = '<pre class="mermaid-error">' + escapeHTML(String(error)) + '</pre>'; }
      observer.unobserve(node);
    }), {rootMargin:'400px'});
    diagrams.forEach(node => observer.observe(node));
  }
})();

