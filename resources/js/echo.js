import Echo from "laravel-echo";
import Pusher from "pusher-js";

// Setup Pusher/Reverb protocol
window.Pusher = Pusher;


const isHttps = window.location.protocol === "https:";

window.Echo = new Echo({
  broadcaster: "pusher",
  key: import.meta.env.VITE_PUSHER_APP_KEY || "masjidalanhar-key",
  
  cluster: "mt1",
  wsHost: window.location.hostname,
  wsPort: isHttps ? 443 : 8081,
  wssPort: isHttps ? 443 : 8081,
  forceTLS: isHttps,
  encrypted: isHttps,
  enabledTransports: isHttps ? ["ws", "wss"] : ["ws"],
  namespace: false,
});


// Test connection availability
setTimeout(() => {
  if (window.Echo?.connector) {
  } else {
  }
}, 500);

export default window.Echo;
