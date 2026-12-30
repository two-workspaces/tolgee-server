// Railway wrapper: a plain page on $PORT that says why Tolgee isn't running, so a bad variable, too
// little memory or an unreachable database shows a reason instead of a crash loop. Answers 200 on
// every path (the healthcheck is /actuator/health), so the deploy stays up and shows the page.
// Usage: java Notice FILE   (first line: title, the rest: paragraphs separated by blank lines)
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;

public class Notice {
  static String html(String s) {
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replaceAll("`([^`]+)`", "<code>$1</code>");
  }

  static byte[] page(Path file) {
    String text;
    try { text = Files.readString(file); } catch (IOException e) { text = "Tolgee is starting\n"; }
    String[] parts = text.split("\n", 2);
    StringBuilder body = new StringBuilder();
    for (String p : (parts.length > 1 ? parts[1] : "").split("\n\\s*\n"))
      if (!p.isBlank()) body.append("<p>").append(html(p.strip())).append("</p>");
    return ("<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width\">"
        + "<meta http-equiv=\"refresh\" content=\"30\"><title>" + html(parts[0]) + "</title><style>"
        + "body{font:16px/1.55 system-ui,sans-serif;max-width:44rem;margin:4rem auto;padding:0 1.25rem;color:#1f2933}"
        + "h1{font-size:1.45rem;color:#b42318}code{background:#eef2f6;padding:.1rem .3rem;border-radius:4px;font-size:.92em}"
        + "small{color:#66788a}</style></head><body><h1>" + html(parts[0]) + "</h1>" + body
        + "<p><small>Shown by the Railway template's start script. This page reloads every 30 seconds.</small></p></body></html>")
        .getBytes(StandardCharsets.UTF_8);
  }

  public static void main(String[] args) throws Exception {
    Path file = Path.of(args[0]);
    HttpServer server = HttpServer.create(new InetSocketAddress("::", Integer.parseInt(System.getenv("PORT"))), 0);
    server.createContext("/", exchange -> {
      byte[] data = page(file);
      exchange.getResponseHeaders().set("Content-Type", "text/html; charset=utf-8");
      exchange.getResponseHeaders().set("Cache-Control", "no-store");
      boolean head = exchange.getRequestMethod().equals("HEAD");
      exchange.sendResponseHeaders(200, head ? -1 : data.length);
      if (!head) exchange.getResponseBody().write(data);
      exchange.close();
    });
    server.start();
  }
}
