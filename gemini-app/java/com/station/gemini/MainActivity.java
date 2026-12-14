package com.station.gemini;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.DialogInterface;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.graphics.Typeface;
import android.os.Bundle;
import android.text.InputType;
import android.text.Spannable;
import android.text.SpannableStringBuilder;
import android.text.method.ScrollingMovementMethod;
import android.text.style.ForegroundColorSpan;
import android.text.style.StyleSpan;
import android.util.Base64;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.View;
import android.view.WindowManager;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.Button;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

public class MainActivity extends Activity {

    /** Put your own Gemini API key here (https://aistudio.google.com/apikey). */
    private static final String API_KEY = "YOUR_GEMINI_API_KEY";
    private static final String BASE = "https://generativelanguage.googleapis.com/v1beta";
    private static final String PREFS = "gemini";
    private static final String PREF_MODEL = "model_v2";

    private static final String SSH_DB = "/odm/bin/dropbearmulti";
    private static final String SSH_PORT = "2222";
    /**
     * Base64 of the ed25519 private key the app uses for the local root SSH
     * (127.0.0.1:2222). Generate your own, base64-encode it and paste it here;
     * the matching public key must be in /data/dropbear/.ssh/authorized_keys.
     * See docs/GEMINI-APP.md for the exact commands.
     */
    private static final String SSH_KEY_B64 = "YOUR_ED25519_PRIVATE_KEY_BASE64";

    private static final String SYSTEM_PROMPT =
            "Ты — Gemini, ИИ-ассистент, встроенный в Яндекс Станцию Макс. " +
            "Отвечай по-русски, дружелюбно и по существу. Ты работаешь на телевизоре, " +
            "поэтому структурируй ответ короткими абзацами и не растекайся мыслью. " +
            "У пользователя есть root-доступ к станции: если он просит выполнить действие, " +
            "предложи конкретную shell-команду, а он запустит её через этот же чат, " +
            "начав сообщение с восклицательного знака.";

    private static final String[] FALLBACK = {
            "gemini-4-neon",
            "gemini-4-hydrogen",
            "gemini-4-carbon",
            "gemini-4-argon",
            "gemini-3.8-flash",
            "gemini-3.7-flash",
            "gemini-3.6-flash",
            "gemini-3.5-flash",
            "gemini-3.5-flash-lite",
            "gemini-3.1-pro-preview",
            "gemini-3.1-flash-lite",
            "gemini-flash-latest",
            "gemini-flash-lite-latest"
    };

    private static final int MATCH = LinearLayout.LayoutParams.MATCH_PARENT;
    private static final int WRAP = LinearLayout.LayoutParams.WRAP_CONTENT;

    private static final int COLOR_BG = Color.rgb(11, 15, 20);
    private static final int COLOR_TEXT = Color.rgb(232, 234, 237);
    private static final int COLOR_MUTED = Color.rgb(154, 160, 166);
    private static final int COLOR_USER = Color.rgb(174, 203, 250);
    private static final int COLOR_MODEL = Color.rgb(129, 201, 149);
    private static final int COLOR_ERROR = Color.rgb(242, 139, 130);
    private static final int COLOR_ROOT = Color.rgb(255, 183, 77);

    private final ExecutorService executor = Executors.newSingleThreadExecutor();
    private final ArrayList<JSONObject> history = new ArrayList<JSONObject>();

    private SharedPreferences prefs;
    private volatile String model;
    private volatile String discoveryError;
    private boolean discovering;
    private boolean busy;
    private String pending;

    private TextView statusView;
    private TextView chatView;
    private EditText inputView;
    private Button sendButton;
    private Button rootButton;
    private ScrollView scrollView;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        getWindow().setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_HIDDEN
                | WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE);
        getWindow().setFlags(WindowManager.LayoutParams.FLAG_FULLSCREEN,
                WindowManager.LayoutParams.FLAG_FULLSCREEN);
        getWindow().getDecorView().setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                        | View.SYSTEM_UI_FLAG_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_STABLE);

        prefs = getSharedPreferences(PREFS, MODE_PRIVATE);
        buildUi();

        model = prefs.getString(PREF_MODEL, null);

        String p = getIntent() != null ? getIntent().getStringExtra("prompt") : null;
        if (p != null && p.trim().length() > 0) pending = p.trim();

        if (model != null) {
            setStatus("Модель: " + model);
        } else if (pending == null || !pending.startsWith("!")) {
            startDiscovery();
        } else {
            setStatus("Root: готов");
        }
        maybeSendPending();
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        String p = intent != null ? intent.getStringExtra("prompt") : null;
        if (p != null && p.trim().length() > 0) {
            pending = p.trim();
            maybeSendPending();
        }
    }

    @Override
    protected void onDestroy() {
        executor.shutdownNow();
        super.onDestroy();
    }

    private void buildUi() {
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(COLOR_BG);
        int pad = dp(28);
        root.setPadding(pad, dp(16), pad, dp(14));

        LinearLayout topRow = new LinearLayout(this);
        topRow.setOrientation(LinearLayout.HORIZONTAL);
        topRow.setGravity(Gravity.CENTER_VERTICAL);

        statusView = new TextView(this);
        statusView.setTextSize(15);
        statusView.setTextColor(COLOR_MUTED);
        statusView.setText("Запуск…");
        topRow.addView(statusView, new LinearLayout.LayoutParams(0, WRAP, 1f));

        rootButton = new Button(this);
        rootButton.setText("ROOT");
        rootButton.setTextSize(14);
        rootButton.setAllCaps(false);
        rootButton.setTextColor(COLOR_ROOT);
        rootButton.setBackgroundColor(Color.rgb(28, 33, 40));
        rootButton.setPadding(dp(16), 0, dp(16), 0);
        rootButton.setMinWidth(0);
        rootButton.setMinimumWidth(0);
        rootButton.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                showRootDialog();
            }
        });
        topRow.addView(rootButton, new LinearLayout.LayoutParams(WRAP, WRAP));

        root.addView(topRow, new LinearLayout.LayoutParams(MATCH, WRAP));

        TextView title = new TextView(this);
        title.setText("Gemini");
        title.setTextSize(30);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        title.setTextColor(COLOR_TEXT);
        title.setPadding(0, dp(2), 0, dp(8));
        root.addView(title, new LinearLayout.LayoutParams(MATCH, WRAP));

        scrollView = new ScrollView(this);
        scrollView.setFillViewport(true);
        chatView = new TextView(this);
        chatView.setTextSize(20);
        chatView.setTextColor(COLOR_TEXT);
        chatView.setTextIsSelectable(true);
        chatView.setLineSpacing(dp(2), 1.15f);
        scrollView.addView(chatView, new FrameLayout.LayoutParams(MATCH, WRAP));
        root.addView(scrollView, new LinearLayout.LayoutParams(MATCH, 0, 1f));

        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(0, dp(10), 0, 0);

        inputView = new EditText(this);
        inputView.setHint("Спроси Gemini… или !команда для root");
        inputView.setHintTextColor(Color.rgb(120, 126, 134));
        inputView.setTextColor(COLOR_TEXT);
        inputView.setTextSize(20);
        inputView.setSingleLine(true);
        inputView.setInputType(InputType.TYPE_CLASS_TEXT);
        inputView.setImeOptions(EditorInfo.IME_ACTION_SEND);
        inputView.setPadding(dp(6), dp(8), dp(6), dp(8));
        inputView.setOnEditorActionListener(new TextView.OnEditorActionListener() {
            @Override
            public boolean onEditorAction(TextView v, int actionId, KeyEvent event) {
                if (actionId == EditorInfo.IME_ACTION_SEND
                        || (event != null
                        && event.getAction() == KeyEvent.ACTION_DOWN
                        && event.getKeyCode() == KeyEvent.KEYCODE_ENTER)) {
                    send();
                    return true;
                }
                return false;
            }
        });
        row.addView(inputView, new LinearLayout.LayoutParams(0, WRAP, 1f));

        sendButton = new Button(this);
        sendButton.setText("Отправить");
        sendButton.setTextSize(18);
        sendButton.setAllCaps(false);
        sendButton.setTextColor(Color.rgb(16, 20, 26));
        sendButton.setBackgroundColor(Color.rgb(138, 180, 248));
        sendButton.setPadding(dp(24), 0, dp(24), 0);
        sendButton.setMinWidth(0);
        sendButton.setMinimumWidth(0);
        sendButton.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                send();
            }
        });
        LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(WRAP, WRAP);
        bp.setMargins(dp(12), 0, 0, 0);
        row.addView(sendButton, bp);

        root.addView(row, new LinearLayout.LayoutParams(MATCH, WRAP));
        setContentView(root);
        inputView.requestFocus();
        inputView.postDelayed(new Runnable() {
            @Override
            public void run() {
                hideIme();
            }
        }, 600);
    }

    private void startDiscovery() {
        if (discovering) return;
        discovering = true;
        setStatus("Ищу рабочую модель…");
        executor.execute(new Runnable() {
            @Override
            public void run() {
                final String found = discoverNow();
                runOnUiThread(new Runnable() {
                    @Override
                    public void run() {
                        discovering = false;
                        if (found != null) {
                            setStatus("Модель: " + found);
                            maybeSendPending();
                        } else {
                            String err = discoveryError;
                            setStatus("Не нашёл рабочую модель"
                                    + (err != null ? " — " + err : ""));
                        }
                    }
                });
            }
        });
    }

    /**
     * Lists available chat models, probes them from cheapest to most expensive
     * and returns the first one that really answers. Runs on a worker thread.
     */
    private String discoverNow() {
        discoveryError = null;
        ArrayList<String> candidates = new ArrayList<String>();

        try {
            String resp = httpJson("GET", BASE + "/models", null, 30000);
            JSONObject o = new JSONObject(resp);
            JSONArray arr = o.optJSONArray("models");
            if (arr != null) {
                for (int i = 0; i < arr.length(); i++) {
                    JSONObject m = arr.getJSONObject(i);
                    JSONArray methods = m.optJSONArray("supportedGenerationMethods");
                    boolean chat = false;
                    if (methods != null) {
                        for (int j = 0; j < methods.length(); j++) {
                            if ("generateContent".equals(methods.optString(j))) {
                                chat = true;
                                break;
                            }
                        }
                    }
                    if (!chat) continue;
                    String name = m.optString("name", "");
                    if (name.startsWith("models/")) {
                        name = name.substring("models/".length());
                    }
                    if (name.length() == 0 || excluded(name)) continue;
                    if (!candidates.contains(name)) candidates.add(name);
                }
            }
        } catch (Exception e) {
            discoveryError = "список: " + shortMsg(e);
        }

        for (int i = 0; i < FALLBACK.length; i++) {
            if (!candidates.contains(FALLBACK[i])) candidates.add(FALLBACK[i]);
        }

        Collections.sort(candidates, new Comparator<String>() {
            @Override
            public int compare(String a, String b) {
                int d = score(b) - score(a);
                return d != 0 ? d : a.compareTo(b);
            }
        });

        int probed = 0;
        for (int i = 0; i < candidates.size() && probed < 12; i++) {
            String name = candidates.get(i);
            probed++;
            try {
                probeModel(name);
                model = name;
                prefs.edit().putString(PREF_MODEL, name).apply();
                return name;
            } catch (ApiException e) {
                discoveryError = name + ": HTTP " + e.code;
            } catch (Exception e) {
                discoveryError = name + ": " + shortMsg(e);
            }
        }
        return null;
    }

    private void probeModel(String name) throws Exception {
        JSONObject body = new JSONObject();
        JSONArray contents = new JSONArray();
        contents.put(message("user", "ping"));
        body.put("contents", contents);
        JSONObject gen = new JSONObject();
        gen.put("maxOutputTokens", 1024);
        gen.put("temperature", 0);
        body.put("generationConfig", gen);
        String resp = httpJson("POST", BASE + "/models/" + name + ":generateContent", body, 60000);
        if (extractText(new JSONObject(resp)).trim().length() == 0) {
            throw new IOException("empty response");
        }
    }

    private void send() {
        if (busy) return;
        String text = inputView.getText().toString().trim();
        if (text.length() == 0) return;

        hideIme();
        inputView.setText("");

        if (text.startsWith("!")) {
            final String cmd = text.substring(1).trim();
            if (cmd.length() == 0) {
                append("Root", "Пустая команда", COLOR_ERROR);
                return;
            }
            append("Root", "$ " + cmd, COLOR_ROOT);
            busy = true;
            setBusyUi(true);
            setStatus("Root: выполняю…");
            executor.execute(new Runnable() {
                @Override
                public void run() {
                    final String out = rootExec(cmd);
                    appendBg("Root", out, COLOR_TEXT);
                    runOnUiThread(new Runnable() {
                        @Override
                        public void run() {
                            busy = false;
                            setBusyUi(false);
                            setStatus(model != null ? "Модель: " + model : "Root: готов");
                        }
                    });
                }
            });
            return;
        }

        if (model == null) {
            pending = text;
            setStatus("Модель ещё ищется…");
            startDiscovery();
            return;
        }

        JSONObject userMsg;
        try {
            String prepared = history.isEmpty() ? SYSTEM_PROMPT + "\n\n" + text : text;
            userMsg = message("user", prepared);
        } catch (Exception e) {
            append("Ошибка", "Не удалось подготовить запрос: " + shortMsg(e), COLOR_ERROR);
            return;
        }

        inputView.setText("");
        append("Вы", text, COLOR_USER);
        history.add(userMsg);
        trimHistory();
        busy = true;
        setBusyUi(true);
        setStatus("Gemini печатает…");

        executor.execute(new Runnable() {
            @Override
            public void run() {
                try {
                    String reply;
                    try {
                        reply = generate();
                    } catch (ApiException e) {
                        if (!isRetryable(e.code)) throw e;

                        model = null;
                        prefs.edit().remove(PREF_MODEL).apply();
                        runOnUiThread(new Runnable() {
                            @Override
                            public void run() {
                                setStatus("Переискиваю модель…");
                            }
                        });
                        String next = discoverNow();
                        if (next == null) throw e;
                        reply = generate();
                    }

                    if (reply == null || reply.trim().length() == 0) {
                        reply = "(пустой ответ)";
                    } else {
                        history.add(message("model", reply));
                        trimHistory();
                    }

                    appendBg("Gemini", reply, COLOR_MODEL);
                    final String used = model;
                    runOnUiThread(new Runnable() {
                        @Override
                        public void run() {
                            setStatus("Модель: " + used);
                        }
                    });
                } catch (ApiException e) {
                    appendBg("Ошибка", humanError(e), COLOR_ERROR);
                    runOnUiThread(new Runnable() {
                        @Override
                        public void run() {
                            setStatus("Ошибка API");
                        }
                    });
                } catch (Exception e) {
                    appendBg("Ошибка", shortMsg(e), COLOR_ERROR);
                    runOnUiThread(new Runnable() {
                        @Override
                        public void run() {
                            setStatus("Ошибка сети");
                        }
                    });
                } finally {
                    runOnUiThread(new Runnable() {
                        @Override
                        public void run() {
                            busy = false;
                            setBusyUi(false);
                        }
                    });
                }
            }
        });
    }

    private String generate() throws Exception {
        JSONObject body = new JSONObject();
        JSONArray contents = new JSONArray();
        for (int i = 0; i < history.size(); i++) {
            contents.put(history.get(i));
        }
        body.put("contents", contents);

        JSONObject gen = new JSONObject();
        gen.put("temperature", 0.7);
        gen.put("maxOutputTokens", 8192);
        body.put("generationConfig", gen);

        String url = BASE + "/models/" + model + ":generateContent";
        String resp = httpJson("POST", url, body, 180000);
        JSONObject o = new JSONObject(resp);

        String text = extractText(o);
        if (text.trim().length() > 0) return text;

        JSONObject fb = o.optJSONObject("promptFeedback");
        if (fb != null) {
            String reason = fb.optString("blockReason", "");
            if (reason.length() > 0) return "Запрос заблокирован: " + reason;
        }
        return "";
    }

    private String extractText(JSONObject o) throws Exception {
        JSONArray cands = o.optJSONArray("candidates");
        if (cands != null && cands.length() > 0) {
            JSONObject content = cands.getJSONObject(0).optJSONObject("content");
            if (content != null) {
                JSONArray parts = content.optJSONArray("parts");
                if (parts != null) {
                    StringBuilder sb = new StringBuilder();
                    for (int i = 0; i < parts.length(); i++) {
                        String t = parts.getJSONObject(i).optString("text", "");
                        if (t.length() > 0) {
                            if (sb.length() > 0) sb.append('\n');
                            sb.append(t);
                        }
                    }
                    return sb.toString();
                }
            }
        }
        return "";
    }

    private JSONObject message(String role, String text) throws Exception {
        JSONObject m = new JSONObject();
        m.put("role", role);
        JSONArray parts = new JSONArray();
        JSONObject p = new JSONObject();
        p.put("text", text);
        parts.put(p);
        m.put("parts", parts);
        return m;
    }

    private String httpJson(String method, String url, JSONObject body, int readTimeout)
            throws IOException, ApiException {
        HttpURLConnection c = null;
        try {
            c = (HttpURLConnection) new URL(url).openConnection();
            c.setRequestMethod(method);
            c.setConnectTimeout(10000);
            c.setReadTimeout(readTimeout);
            c.setRequestProperty("x-goog-api-key", API_KEY);
            c.setRequestProperty("Accept", "application/json");
            c.setRequestProperty("Content-Type", "application/json; charset=utf-8");

            if (body != null) {
                byte[] data = body.toString().getBytes("UTF-8");
                c.setDoOutput(true);
                c.setFixedLengthStreamingMode(data.length);
                OutputStream os = c.getOutputStream();
                os.write(data);
                os.close();
            }

            int code = c.getResponseCode();
            InputStream is = (code >= 200 && code < 300) ? c.getInputStream() : c.getErrorStream();
            String resp = readAll(is);
            if (code < 200 || code >= 300) {
                throw new ApiException(code, resp);
            }
            return resp;
        } finally {
            if (c != null) c.disconnect();
        }
    }

    private String readAll(InputStream is) throws IOException {
        if (is == null) return "";
        BufferedReader br = new BufferedReader(new InputStreamReader(is, "UTF-8"));
        StringBuilder sb = new StringBuilder();
        String line;
        while ((line = br.readLine()) != null) {
            sb.append(line).append('\n');
        }
        br.close();
        return sb.toString();
    }

    private void maybeSendPending() {
        if (pending == null) return;
        String p = pending;
        pending = null;
        inputView.setText(p);
        send();
    }

    private void append(String who, String text, int color) {
        SpannableStringBuilder sb = new SpannableStringBuilder(chatView.getText());
        if (sb.length() > 0) sb.append("\n\n");
        int start = sb.length();
        sb.append(who).append('\n');
        sb.setSpan(new StyleSpan(Typeface.BOLD), start, start + who.length(),
                Spannable.SPAN_EXCLUSIVE_EXCLUSIVE);
        sb.setSpan(new ForegroundColorSpan(color), start, start + who.length(),
                Spannable.SPAN_EXCLUSIVE_EXCLUSIVE);
        sb.append(text);
        chatView.setText(sb);
        scrollView.post(new Runnable() {
            @Override
            public void run() {
                scrollView.fullScroll(View.FOCUS_DOWN);
            }
        });
    }

    private void appendBg(final String who, final String text, final int color) {
        runOnUiThread(new Runnable() {
            @Override
            public void run() {
                append(who, text, color);
            }
        });
    }

    private void setStatus(final String s) {
        runOnUiThread(new Runnable() {
            @Override
            public void run() {
                if (statusView != null) statusView.setText(s);
            }
        });
    }

    private void setBusyUi(final boolean b) {
        runOnUiThread(new Runnable() {
            @Override
            public void run() {
                sendButton.setEnabled(!b);
                inputView.setEnabled(!b);
                sendButton.setAlpha(b ? 0.5f : 1f);
                inputView.setAlpha(b ? 0.6f : 1f);
                if (!b) {
                    inputView.requestFocus();
                    inputView.post(new Runnable() {
                        @Override
                        public void run() {
                            hideIme();
                        }
                    });
                }
            }
        });
    }

    private void trimHistory() {
        while (history.size() > 16) {
            history.remove(0);
        }
    }

    private boolean isRetryable(int code) {
        return code == 404 || code == 429 || code == 500 || code == 503;
    }

    private String humanError(ApiException e) {
        if (e.code == 429) return "Лимит запросов исчерпан. Подожди немного и попробуй снова.";
        if (e.code == 403) return "Ключ API не даёт доступа к модели.";
        if (e.code == 404) return "Модель не найдена.";
        if (e.code >= 500) return "Сервер Gemini перегружен. Попробуй ещё раз.";
        String m = apiMessage(e.body);
        return (m.length() > 0 ? m : "Ошибка API") + " (HTTP " + e.code + ")";
    }

    private String apiMessage(String body) {
        if (body == null) return "";
        try {
            JSONObject err = new JSONObject(body).optJSONObject("error");
            if (err != null) {
                String m = err.optString("message", "");
                if (m.length() > 0) return m;
            }
        } catch (Exception ignored) {
            // fall through
        }
        return body.length() > 300 ? body.substring(0, 300) : body;
    }

    private String shortMsg(Throwable e) {
        String m = e != null ? e.getMessage() : null;
        if (m == null || m.length() == 0) m = e != null ? e.getClass().getSimpleName() : "ошибка";
        return m.length() > 160 ? m.substring(0, 160) : m;
    }

    private static boolean excluded(String name) {
        String s = name.toLowerCase();
        String[] bad = {"tts", "image", "transcribe", "lyria", "embedding",
                "aqa", "veo", "imagen", "nano-banana", "gemma", "omni"};
        for (int i = 0; i < bad.length; i++) {
            if (s.contains(bad[i])) return true;
        }
        return false;
    }

    private static int score(String n) {
        int s = 0;
        if (n.startsWith("gemini-4-")) s += 120;
        else if (n.startsWith("gemini-3.8")) s += 90;
        else if (n.startsWith("gemini-3.7")) s += 85;
        else if (n.startsWith("gemini-3.6")) s += 80;
        else if (n.startsWith("gemini-3.5")) s += 75;
        else if (n.startsWith("gemini-3.1")) s += 50;
        else if (n.startsWith("gemini-3.")) s += 40;
        else if (n.startsWith("gemini-flash")) s += 25;
        else if (n.startsWith("gemini-2.")) s += 15;
        if (n.contains("flash-lite")) s -= 5;
        if (n.contains("preview")) s -= 8;
        if (n.startsWith("gemini-4-")) {
            if (n.contains("neon")) s += 5;
            else if (n.contains("hydrogen")) s += 4;
            else if (n.contains("carbon")) s += 3;
            else if (n.contains("argon")) s += 2;
        }
        return s;
    }

    private int dp(int v) {
        return (int) (v * getResources().getDisplayMetrics().density + 0.5f);
    }

    private void hideIme() {
        InputMethodManager imm =
                (InputMethodManager) getSystemService(INPUT_METHOD_SERVICE);
        if (imm != null && inputView != null) {
            imm.hideSoftInputFromWindow(inputView.getWindowToken(), 0);
        }
    }

    private void showRootDialog() {
        LinearLayout layout = new LinearLayout(this);
        layout.setOrientation(LinearLayout.VERTICAL);
        layout.setPadding(dp(20), dp(8), dp(20), 0);

        final EditText cmd = new EditText(this);
        cmd.setHint("id; getenforce; pm list packages");
        cmd.setHintTextColor(COLOR_MUTED);
        cmd.setTextColor(COLOR_TEXT);
        cmd.setTextSize(16);
        cmd.setSingleLine(true);
        layout.addView(cmd, new LinearLayout.LayoutParams(MATCH, WRAP));

        final TextView out = new TextView(this);
        out.setTextColor(COLOR_TEXT);
        out.setTextSize(14);
        out.setTypeface(Typeface.MONOSPACE);
        out.setTextIsSelectable(true);
        out.setText("Команды выполняются от root через SSH на 127.0.0.1:" + SSH_PORT + ".");

        ScrollView sc = new ScrollView(this);
        sc.setPadding(0, dp(8), 0, 0);
        sc.addView(out, new FrameLayout.LayoutParams(MATCH, WRAP));
        layout.addView(sc, new LinearLayout.LayoutParams(MATCH, dp(260)));

        AlertDialog.Builder b = new AlertDialog.Builder(this);
        b.setTitle("Root-консоль");
        b.setView(layout);
        b.setPositiveButton("Выполнить", null);
        b.setNegativeButton("Закрыть", null);
        final AlertDialog dialog = b.create();
        dialog.show();

        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                final String c = cmd.getText().toString().trim();
                if (c.length() == 0) return;
                out.setText("$ " + c + "\n\nВыполняю…");
                executor.execute(new Runnable() {
                    @Override
                    public void run() {
                        final String r = rootExec(c);
                        runOnUiThread(new Runnable() {
                            @Override
                            public void run() {
                                out.setText("$ " + c + "\n\n" + r);
                            }
                        });
                    }
                });
            }
        });
        dialog.getButton(AlertDialog.BUTTON_NEGATIVE).setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                dialog.dismiss();
            }
        });
    }

    private String ensureRootKey() throws IOException {
        if (SSH_KEY_B64.startsWith("YOUR_")) {
            throw new IOException("SSH key not configured: set SSH_KEY_B64 in MainActivity.java");
        }
        File key = new File(getFilesDir(), "id_gemini.db");
        if (!key.exists() || key.length() == 0) {
            byte[] data = Base64.decode(SSH_KEY_B64, Base64.DEFAULT);
            FileOutputStream fos = openFileOutput("id_gemini.db", MODE_PRIVATE);
            try {
                fos.write(data);
            } finally {
                fos.close();
            }
        }
        File ssh = new File(getFilesDir(), ".ssh");
        if (!ssh.exists()) ssh.mkdirs();
        return key.getAbsolutePath();
    }

    private String rootExec(String cmd) {
        try {
            String keyPath = ensureRootKey();
            ProcessBuilder pb = new ProcessBuilder(SSH_DB, "dbclient", "-y",
                    "-i", keyPath, "-p", SSH_PORT, "root@127.0.0.1", cmd);
            pb.redirectErrorStream(true);
            pb.environment().put("HOME", getFilesDir().getAbsolutePath());
            final Process proc = pb.start();
            final StringBuilder out = new StringBuilder();
            Thread reader = new Thread(new Runnable() {
                @Override
                public void run() {
                    BufferedReader br = null;
                    try {
                        br = new BufferedReader(
                                new InputStreamReader(proc.getInputStream(), "UTF-8"));
                        String line;
                        while ((line = br.readLine()) != null) {
                            if (out.length() < 200000) out.append(line).append('\n');
                        }
                    } catch (Exception ignored) {
                        // stream closed
                    } finally {
                        if (br != null) {
                            try {
                                br.close();
                            } catch (Exception ignored) {
                                // ignore
                            }
                        }
                    }
                }
            });
            reader.start();
            boolean done = proc.waitFor(30, TimeUnit.SECONDS);
            if (!done) proc.destroy();
            reader.join(2000);
            String text = filterRootOutput(out.toString());
            if (!done) {
                text += "\n(таймаут 30 с, процесс остановлен)";
            } else {
                try {
                    int code = proc.exitValue();
                    if (code != 0) text += "\n(exit " + code + ")";
                } catch (Exception ignored) {
                    // no exit code
                }
            }
            return text.length() == 0 ? "(пусто)" : text;
        } catch (Exception e) {
            return "Ошибка root: " + shortMsg(e);
        }
    }

    private String filterRootOutput(String s) {
        StringBuilder sb = new StringBuilder();
        String[] lines = s.split("\n");
        for (int i = 0; i < lines.length; i++) {
            String line = lines[i];
            String t = line.trim();
            if (t.length() == 0) {
                sb.append('\n');
                continue;
            }
            if (t.startsWith("dbclient: Warning: failed to identify current user")) continue;
            if (t.startsWith("dbclient: Warning: failed creating")) continue;
            if (t.equals("dbclient:")) continue;
            if (t.startsWith("Host '") && t.endsWith("key accepted unconditionally.")) continue;
            if (t.startsWith("(ssh-ed25519 fingerprint")) continue;
            sb.append(line).append('\n');
        }
        return sb.toString().trim();
    }

    private static class ApiException extends Exception {
        final int code;
        final String body;

        ApiException(int code, String body) {
            super("HTTP " + code);
            this.code = code;
            this.body = body;
        }
    }
}
