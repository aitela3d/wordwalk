// Runs before the first paint: applies the saved theme, accent and language without a flash.
(function () {
  var p
  try { p = JSON.parse(localStorage.getItem('wordwalk.prefs') || 'null') } catch (e) { p = null }
  p = p || {}
  var d = document.documentElement
  // Dark first, like the Mac app.
  var light = p.theme === 'light' || (p.theme === 'system' && matchMedia('(prefers-color-scheme: light)').matches)
  d.dataset.theme = light ? 'light' : 'dark'
  d.dataset.accent = p.accent || 'sky'
  d.lang = p.lang === 'en' ? 'en' : 'ru'
  document.querySelector('meta[name="theme-color"]').content = light ? '#F4F4F6' : '#121316'
})()
