// Mobile nav toggle
(function () {
  var toggle = document.querySelector('.nav-toggle');
  var nav = toggle && toggle.closest('nav');
  if (!toggle || !nav) return;
  // Only now, with the button known to be wired up, does the stylesheet
  // get permission to collapse the links behind it. See the `js-nav`
  // rules in style.css.
  nav.classList.add('js-nav');
  toggle.addEventListener('click', function () {
    var open = nav.classList.toggle('open');
    toggle.setAttribute('aria-expanded', String(open));
  });
})();

// Show when #top leaves viewport; hide when visible again.
(function () {
  var btn = document.querySelector('.back-to-top');
  var top = document.querySelector('#top');
  if (!btn || !top) return;

  function show() { btn.classList.add('is-visible'); }
  function hide() { btn.classList.remove('is-visible'); }

  if ('IntersectionObserver' in window) {
    new IntersectionObserver(function (entries) {
      entries[0].isIntersecting ? hide() : show();
    }).observe(top);
  } else {
    window.addEventListener('scroll', function () {
      (window.scrollY || document.documentElement.scrollTop) > 400 ? show() : hide();
    }, { passive: true });
  }
})();

// A video hero (filters/hero-video.lua) has no autoplay attribute; start
// it here unless the reader has asked for reduced motion or for reduced
// data (Save-Data: autoplay would fetch the whole file, megabytes, where
// the poster costs nothing more). Either way its controls can play,
// pause, or replay it.
(function () {
  var video = document.querySelector('.hero video');
  var conn = navigator.connection;
  if (!video || window.matchMedia('(prefers-reduced-motion: reduce)').matches ||
    (conn && conn.saveData)) return;
  var p = video.play();
  if (p) p.catch(function () {});
})();

// Tap a figure to see it full screen; tap anywhere (or Escape) to close.
// The image is wrapped in a button here rather than in a link by a pandoc
// filter: pandoc hides the duplicate <figcaption> from screen readers only
// while the figure's content is a bare image (see filters/figures.lua).
// The button's accessible name is the image's alt, so nothing is lost.
(function () {
  var imgs = document.querySelectorAll('figure > img');
  if (!imgs.length || typeof HTMLDialogElement !== 'function') return;

  var dialog = document.createElement('dialog');
  dialog.className = 'figure-lightbox';
  dialog.setAttribute('aria-label', 'Enlarged figure');
  dialog.innerHTML = '<button type="button" class="figure-lightbox-close"' +
    ' aria-label="Close">&times;</button><img alt=""><p aria-hidden="true"></p>';
  document.body.appendChild(dialog);
  var big = dialog.querySelector('img');
  var cap = dialog.querySelector('p');
  var opener;

  Array.prototype.forEach.call(imgs, function (img) {
    var btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'figure-zoom';
    btn.title = 'Enlarge figure';
    btn.setAttribute('aria-haspopup', 'dialog');
    img.parentNode.insertBefore(btn, img);
    btn.appendChild(img);
    btn.addEventListener('click', function () {
      var fc = btn.parentNode.querySelector('figcaption');
      opener = btn;
      big.src = img.currentSrc || img.src;
      big.alt = img.alt;
      cap.innerHTML = fc ? fc.innerHTML : '';
      dialog.showModal();
    });
  });

  // The dialog fills the screen, so every click inside it, the close
  // button included, means "done".
  dialog.addEventListener('click', function () { dialog.close(); });
  dialog.addEventListener('close', function () {
    if (opener) opener.focus({ preventScroll: true });
  });
})();

// Footnote previews. The long essays carry 70-odd notes each, and a note
// link otherwise jumps the reader tens of screens down to the notes and
// back. With the Popover API the note opens in place, under its marker;
// Escape, a click elsewhere, or the marker again closes it, and a link
// inside still goes to the notes section. Without the API (Safari < 17,
// Firefox < 125) or without the script, the marker is the same plain
// in-page link it always was.
(function () {
  var refs = document.querySelectorAll('a.footnote-ref');
  if (!refs.length || !HTMLElement.prototype.hasOwnProperty('popover')) return;

  var pop = document.createElement('div');
  pop.className = 'note-preview';
  pop.setAttribute('popover', '');
  pop.setAttribute('role', 'dialog');
  pop.tabIndex = -1;
  document.body.appendChild(pop);
  var current = null, closedAt = 0;

  function place(ref) {
    var de = document.documentElement;
    var r = ref.getBoundingClientRect();
    var w = pop.offsetWidth, h = pop.offsetHeight, gap = 6, edge = 8;
    var left = r.left + r.width / 2 - w / 2;
    left = Math.max(edge, Math.min(left, de.clientWidth - w - edge));
    // Below the marker unless that would run off the bottom and there is
    // more room above.
    var top = r.bottom + gap;
    if (top + h > window.innerHeight - edge && r.top - gap - h > edge) {
      top = r.top - gap - h;
    }
    // The popover sits in the top layer, whose containing block is the
    // initial one, so document coordinates keep it with its marker as
    // the page scrolls.
    pop.style.left = (left + window.scrollX) + 'px';
    pop.style.top = (top + window.scrollY) + 'px';
  }

  Array.prototype.forEach.call(refs, function (ref) {
    ref.addEventListener('click', function (e) {
      var id = decodeURIComponent(ref.hash.slice(1));
      var note = document.getElementById(id);
      if (!note || e.ctrlKey || e.metaKey || e.shiftKey || e.altKey) return;
      e.preventDefault();
      // Clicking the open note's own marker light-dismisses the popover
      // on pointerdown, before this click arrives; treat that as close.
      if (current === ref && Date.now() - closedAt < 400) return;

      var body = note.cloneNode(true);
      Array.prototype.forEach.call(body.querySelectorAll('.footnote-back'),
        function (a) { a.remove(); });
      Array.prototype.forEach.call(body.querySelectorAll('[id]'),
        function (el) { el.removeAttribute('id'); });
      var num = ref.textContent.trim();
      pop.innerHTML = body.innerHTML;
      var more = document.createElement('p');
      more.className = 'note-preview-more';
      more.innerHTML = '<a href="#' + note.id + '">Go to note ' + num + ' in Notes</a>';
      more.firstChild.addEventListener('click', function () { pop.hidePopover(); });
      pop.appendChild(more);
      pop.setAttribute('aria-label', 'Note ' + num);

      current = ref;
      if (!pop.matches(':popover-open')) pop.showPopover();
      place(ref);
      pop.focus({ preventScroll: true });
    });
  });

  pop.addEventListener('toggle', function (e) {
    if (e.newState !== 'closed') return;
    closedAt = Date.now();
    var a = document.activeElement;
    // Return focus to the marker only if it was inside the note (Escape,
    // or a click on the marker); a click elsewhere keeps its own focus.
    if (current && (!a || a === document.body || pop.contains(a))) {
      current.focus({ preventScroll: true });
    }
  });
  window.addEventListener('resize', function () {
    if (pop.matches(':popover-open')) pop.hidePopover();
  });
})();

// Section links: a "#" after each h2-h4 that heads a section with an id
// (--section-divs puts the id on the <section>, not the heading), so a
// reader can cite or share one part of a 10,000-word essay without
// digging the id out of the Contents box. Added here rather than in a
// filter because pandoc builds the table of contents from heading
// content, and a link inside every heading would land in it too.
(function () {
  var hs = document.querySelectorAll(
    'article section[id] > h2, article section[id] > h3, article section[id] > h4');
  Array.prototype.forEach.call(hs, function (h) {
    var a = document.createElement('a');
    a.className = 'heading-link';
    a.href = '#' + h.parentNode.id;
    a.setAttribute('aria-label', 'Link to this section');
    a.textContent = '#';
    h.appendChild(a);
  });
})();

// "Copy citation" beside an article's PDF/BibTeX/RIS links. Where the
// clipboard API is missing or refuses (no permission, an older phone
// browser), it selects the citation instead and says so, rather than
// doing nothing visible.
(function () {
  var cite = document.querySelector('.article-citation');
  var links = document.querySelector('.article-links');
  if (!cite || !links) return;
  var timer;
  function flash(label, message, ms) {
    btn.textContent = label;
    status.textContent = message;
    clearTimeout(timer);
    timer = setTimeout(function () {
      btn.textContent = 'Copy citation';
      status.textContent = '';
    }, ms);
  }
  function selectCitation() {
    var range = document.createRange();
    range.selectNodeContents(cite);
    var sel = window.getSelection();
    sel.removeAllRanges();
    sel.addRange(range);
    flash('Citation selected', 'Citation selected; copy it with your browser', 4000);
  }
  var btn = document.createElement('button');
  btn.type = 'button';
  btn.className = 'copy-citation';
  btn.textContent = 'Copy citation';
  var status = document.createElement('span');
  status.className = 'visually-hidden';
  status.setAttribute('role', 'status');
  links.appendChild(btn);
  links.appendChild(status);
  btn.addEventListener('click', function () {
    var text = cite.textContent.replace(/\s+/g, ' ').trim();
    if (!navigator.clipboard || !navigator.clipboard.writeText) return selectCitation();
    navigator.clipboard.writeText(text).then(function () {
      flash('Copied', 'Citation copied', 2000);
    }, selectCitation);
  });
})();
