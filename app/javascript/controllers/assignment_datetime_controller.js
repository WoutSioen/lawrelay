import { Controller } from "@hotwired/stimulus"

const DATE_PREFIX = /^(\d{1,2})\/(\d{1,2})\/(\d{4})(?:\s|$)/
const TIME_SUFFIX = /(?:^|\s)(\d{1,2}:\d{0,2})\s*$/
const FIFTEEN_MINUTES = 15 * 60 * 1000
const BRUSSELS_CLOCK = new Intl.DateTimeFormat("en-GB", {
  timeZone: "Europe/Brussels", year: "numeric", month: "2-digit", day: "2-digit",
  hour: "2-digit", minute: "2-digit", hourCycle: "h23"
})

function brusselsTime(timestamp = Date.now()) {
  const { year, month, day, hour, minute } = Object.fromEntries(
    BRUSSELS_CLOCK.formatToParts(timestamp).map(({ type, value }) => [type, value])
  )
  return { date: new Date(`${year}-${month}-${day}T00:00:00Z`), hour, minute }
}

// Rails interprets a repeated Brussels clock time as its first occurrence.
function repeatedHour(timestamp) {
  return brusselsTime(timestamp).hour === brusselsTime(timestamp - 60 * 60 * 1000).hour
}

export default class extends Controller {
  static targets = ["input", "toggle", "picker", "month", "days", "hour", "minute", "apply", "expired", "shortcut"]

  connect() {
    if (!this.pickerTarget.showPopover) return

    const locale = this.element.closest("[lang]").lang
    this.monthFormat = new Intl.DateTimeFormat(locale, { month: "long", year: "numeric", timeZone: "UTC" })
    this.dayFormat = new Intl.DateTimeFormat(locale, { dateStyle: "full", timeZone: "UTC" })
    this.weekdayFormat = new Intl.DateTimeFormat(locale, { weekday: "short", timeZone: "UTC" })
    this.pickerTarget.hidden = false
    this.toggleTarget.hidden = false
  }

  close() {
    this.pickerTarget.hidePopover?.()
  }

  prepare(event) {
    if (event.newState !== "open") return

    const today = brusselsTime().date
    const parts = this.inputTarget.value.trim().match(DATE_PREFIX)
    this.selectedDay = null
    if (parts) {
      const [, day, month, year] = parts.map(Number)
      const selected = new Date(Date.UTC(year, month - 1, day))
      if (selected.getUTCFullYear() === year && selected.getUTCMonth() === month - 1 && selected.getUTCDate() === day) {
        this.selectedDay = selected
      }
    }
    const [hour = "", minute = ""] = this.inputTarget.value.match(TIME_SUFFIX)?.[1].split(":") || []
    this.hourTarget.selectedIndex = Number(hour) < 24 ? Number(hour) : 0
    this.minuteTarget.selectedIndex = Number(minute) < 60 ? Number(minute) : 0
    this.checkTime()
    this.showMonth(this.selectedDay || today)
  }

  showMonth(date) {
    this.displayMonth = new Date(date)
    this.displayMonth.setUTCDate(1)
    this.render()
  }

  previous() { this.moveMonth(-1) }
  next() { this.moveMonth(1) }

  today() {
    this.selectShortcutDate(brusselsTime().date)
  }

  inFifteenMinutes() {
    const { date, hour, minute } = brusselsTime(Date.now() + FIFTEEN_MINUTES)
    this.hourTarget.value = hour
    this.minuteTarget.value = minute
    this.selectShortcutDate(date)
  }

  selectShortcutDate(date) {
    this.selectedDay = date
    this.checkTime()
    this.showMonth(date)
  }

  moveMonth(offset) {
    this.displayMonth.setUTCMonth(this.displayMonth.getUTCMonth() + offset)
    this.render()
  }

  render() {
    this.monthTarget.textContent = this.monthFormat.format(this.displayMonth)
    const cells = document.createDocumentFragment()
    for (let index = 0; index < 7; index++) {
      const weekday = document.createElement("span")
      // 1 January 2024 was a Monday.
      weekday.textContent = this.weekdayFormat.format(Date.UTC(2024, 0, 1 + index))
      weekday.setAttribute("aria-hidden", "true")
      cells.append(weekday)
    }

    const month = this.displayMonth.getUTCMonth()
    const day = new Date(this.displayMonth)
    const leadingDays = (day.getUTCDay() + 6) % 7
    for (let index = 0; index < leadingDays; index++) cells.append(document.createElement("span"))
    while (day.getUTCMonth() === month) {
      const button = document.createElement("button")
      button.type = "button"
      button.dataset.day = day.toISOString().slice(0, 10)
      button.textContent = day.getUTCDate()
      button.setAttribute("aria-label", this.dayFormat.format(day))
      button.setAttribute("aria-pressed", String(day.getTime() === this.selectedDay?.getTime()))
      cells.append(button)
      day.setUTCDate(day.getUTCDate() + 1)
    }
    this.daysTarget.replaceChildren(cells)
  }

  choose(event) {
    const button = event.target.closest("button[data-day]")
    if (!button) return

    this.selectedDay = new Date(`${button.dataset.day}T00:00:00Z`)
    this.daysTarget.querySelector('[aria-pressed="true"]')?.setAttribute("aria-pressed", "false")
    button.setAttribute("aria-pressed", "true")
    this.checkTime()
  }

  checkTime() {
    const now = Date.now()
    const { date, hour, minute } = brusselsTime(now)
    const cutoff = hour + (repeatedHour(now) ? "59" : minute)
    const elapsed = this.selectedDay && (this.selectedDay < date ||
      (this.selectedDay.getTime() === date.getTime() && this.hourTarget.value + this.minuteTarget.value <= cutoff))
    this.shortcutTarget.hidden = repeatedHour(now + FIFTEEN_MINUTES)
    this.expiredTarget.hidden = !elapsed
    this.applyTarget.disabled = !this.selectedDay || elapsed
  }

  apply() {
    this.checkTime()
    if (this.applyTarget.disabled || this.inputTarget.disabled) return

    const [year, month, day] = this.selectedDay.toISOString().slice(0, 10).split("-")
    const time = `${this.hourTarget.value}:${this.minuteTarget.value}`
    this.inputTarget.value = `${day}/${month}/${year} ${time}`
    this.inputTarget.dispatchEvent(new Event("input", { bubbles: true }))
    this.inputTarget.dispatchEvent(new Event("change", { bubbles: true }))
    this.close()
    this.toggleTarget.focus()
  }
}
