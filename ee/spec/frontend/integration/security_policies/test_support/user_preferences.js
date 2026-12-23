// What the mock server last saved as the user's advanced editor preference. The save handler
// is the only writer, whatever its transport, so a spec reads the saved value back without
// knowing how it was sent. Empty until a save lands.
let policyAdvancedEditor;

export const savePolicyAdvancedEditor = (value) => {
  policyAdvancedEditor = value;
};

export const savedPolicyAdvancedEditor = () => policyAdvancedEditor;

export const resetSavedUserPreferences = () => {
  policyAdvancedEditor = undefined;
};
