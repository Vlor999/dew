import Foundation

public enum PageTextScript {
  /// The page's text for language detection (capped: the recogniser needs far less).
  public static let pageText = """
  (function(){
    const b = document.body;
    if (!b) return '';
    let out = '';
    const w = document.createTreeWalker(b, 5, {
      acceptNode(n) {
        if (n.nodeType === 1) {
          if (n.hidden) return 2;
          const t = n.nodeName.toUpperCase();
          if (t === 'SCRIPT' || t === 'STYLE' || t === 'NOSCRIPT' || t === 'TEMPLATE' || t === 'SVG') return 2;
          return 3;
        }
        return 1;
      }
    });
    let n;
    while ((n = w.nextNode())) {
      const s = n.nodeValue.trim();
      if (s) {
        out += s + ' ';
        if (out.length >= 4000) break;
      }
    }
    return out.slice(0, 4000);
  })()
  """
}
