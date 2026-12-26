// LiveView hook: tells the server which frame the browser has painted, so a slow browser gets fewer frames, not a queue.
//
//   import {RealtimeDashboard} from "trysac_liveview_realtime_dashboard"
//   new LiveSocket("/live", Socket, {hooks: {RealtimeDashboard}, ...})
export const RealtimeDashboard = {
  mounted() { this.ack() },
  updated() { this.ack() },
  reconnected() {
    this.sent = null
    this.ack()
  },
  ack() {
    const {name, epoch, seq} = this.el.dataset
    const frame = `${epoch}:${seq}`
    if (frame === this.sent) return
    this.sent = frame
    if (seq !== "0") {
      requestAnimationFrame(() => this.pushEvent("dashboard:ack", {name, seq: Number(seq)}))
    }
  }
}
