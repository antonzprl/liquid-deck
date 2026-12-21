// A tiny plugin that speaks Elgato's language, to test Liquid Deck's plugin host.
const arg = (n) => process.argv[process.argv.indexOf(n) + 1];
const info = JSON.parse(arg("-info")), ws = new WebSocket("ws://127.0.0.1:" + arg("-port"));
const send = (o) => ws.send(JSON.stringify(o)), log = (message) => send({ event: "logMessage", payload: { message } });
const counts = {};
const svg = (n) => "data:image/svg+xml;charset=utf8," + encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" width="144" height="144"><rect width="144" height="144" fill="#1c1c1e"/><text x="72" y="96" font-size="72" font-family="Helvetica" font-weight="bold" text-anchor="middle" fill="#ffd60a">${n}</text></svg>`);
const show = (context) => { send({ event: "setTitle", context, payload: { title: "Count " + counts[context] } }); send({ event: "setImage", context, payload: { image: svg(counts[context]) } }); };
ws.onopen = () => { send({ event: arg("-registerEvent"), uuid: arg("-pluginUUID") }); send({ event: "getGlobalSettings", context: arg("-pluginUUID") }); log("DEVICE " + info.devices[0].type + " " + info.devices[0].size.columns + "x" + info.devices[0].size.rows); };
ws.onmessage = (e) => {
  const m = JSON.parse(e.data), c = m.context, s = (m.payload && m.payload.settings) || {};
  switch (m.event) {
    case "willAppear": counts[c] = s.count || 0; log("APPEAR " + c + " " + counts[c]); show(c); break;
    case "keyDown": counts[c]++; send({ event: "setSettings", context: c, payload: { count: counts[c] } }); log("COUNT " + counts[c]); show(c); break;
    case "keyUp": log("UP state " + m.payload.state); break;
    case "didReceiveSettings": counts[c] = s.count || 0; log("SETTINGS " + counts[c]); show(c); break;
    case "propertyInspectorDidAppear": log("PI OPEN"); break;
    case "sendToPlugin": log("FROM PI " + JSON.stringify(m.payload)); send({ event: "sendToPropertyInspector", context: c, payload: { thanks: true } }); break;
    case "didReceiveGlobalSettings": log("GLOBAL " + JSON.stringify(m.payload.settings)); break;
  }
};
