package dev.shellghost.null_autofill_fixture;

import android.app.Activity;
import android.os.Bundle;
import android.text.InputType;
import android.view.View;
import android.view.ViewStructure;
import android.view.autofill.AutofillManager;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.TextView;

/** Synthetic-only application. It never sends, logs or saves credentials. */
public final class FixtureActivity extends Activity {
  private boolean unverified = false;
  private String verifiedHost;
  @Override public void onCreate(Bundle state) {
    super.onCreate(state);
    verifiedHost = getIntent().getStringExtra("verified_host");
    if (verifiedHost != null && !verifiedHost.matches("[a-z0-9-]+(\\.[a-z0-9-]+)+")) verifiedHost = null;
    LinearLayout layout = new LinearLayout(this); layout.setOrientation(LinearLayout.VERTICAL); layout.setPadding(36,80,36,36);
    TextView title = new TextView(this); title.setText("NULL synthetic autofill fixture"); title.setTextSize(22); layout.addView(title);
    TextView mode = new TextView(this); mode.setText("Native application: explicit signing-certificate approval required"); layout.addView(mode);
    EditText username = new EditText(this) {
      @Override public void onProvideAutofillStructure(ViewStructure structure, int flags) { super.onProvideAutofillStructure(structure,flags); if(unverified)structure.setWebDomain("https://unverified.null.example"); else if(verifiedHost!=null)structure.setWebDomain("https://"+verifiedHost); }
    };
    username.setId(View.generateViewId()); username.setHint("Synthetic username"); username.setAutofillHints(View.AUTOFILL_HINT_USERNAME); username.setInputType(InputType.TYPE_CLASS_TEXT|InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS); layout.addView(username);
    EditText password = new EditText(this) {
      @Override public void onProvideAutofillStructure(ViewStructure structure, int flags) { super.onProvideAutofillStructure(structure,flags); if(unverified)structure.setWebDomain("https://unverified.null.example"); else if(verifiedHost!=null)structure.setWebDomain("https://"+verifiedHost); }
    };
    password.setId(View.generateViewId()); password.setHint("Synthetic password"); password.setAutofillHints(View.AUTOFILL_HINT_PASSWORD); password.setInputType(InputType.TYPE_CLASS_TEXT|InputType.TYPE_TEXT_VARIATION_PASSWORD); layout.addView(password);
    TextView result = new TextView(this); result.setText("Not verified");
    Button verify = new Button(this); verify.setText("Verify synthetic fill"); verify.setOnClickListener(view -> result.setText(username.getText().toString().equals("demo@null.example") && password.getText().toString().equals("NULL-synthetic-autofill-password") ? "PASS: synthetic dataset received" : "FAIL: synthetic dataset missing")); layout.addView(verify);
    Button clear = new Button(this); clear.setText("Clear fields"); clear.setOnClickListener(view -> { getSystemService(AutofillManager.class).cancel(); username.setText(""); password.setText(""); result.setText("Not verified"); username.clearFocus(); password.clearFocus(); }); layout.addView(clear);
    Button spoof = new Button(this); spoof.setText("Toggle unverified website claim"); spoof.setOnClickListener(view -> { getSystemService(AutofillManager.class).cancel(); unverified=!unverified; username.setText(""); password.setText(""); username.clearFocus(); password.clearFocus(); mode.setText(unverified?"Unverified website claim: NULL must refuse autofill":"Native application: explicit signing-certificate approval required"); }); layout.addView(spoof);
    layout.addView(result); layout.setFocusableInTouchMode(true); setContentView(layout); layout.requestFocus();
  }
}
