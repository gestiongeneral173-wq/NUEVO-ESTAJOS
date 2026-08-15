/** @type {import('tailwindcss').Config} */
export default {
  content: ["./index.html", "./src/**/*.{js,jsx}"],
  theme: {
    extend: {
      fontFamily: {
        sans: ["Instrument Sans", "ui-sans-serif", "system-ui", "-apple-system", "Segoe UI", "Roboto", "sans-serif"],
        mono: ["IBM Plex Mono", "ui-monospace", "SFMono-Regular", "Menlo", "monospace"],
      },
      // Paleta "Pizarra": grises cálidos y verdes/rojos desaturados.
      colors: {
        gray: {
          50: "#F8F8F6",
          100: "#F1F1EE",
          200: "#E5E6E2",
          300: "#CFD1CC",
          400: "#9DA19C",
          500: "#6E7370",
          600: "#565A57",
          700: "#3C403E",
        },
        green: {
          50: "#F0F4F1",
          100: "#DFE8E2",
          200: "#C4D4C9",
          300: "#9DB7A6",
          700: "#264A38",
        },
        red: {
          50: "#FAF2F0",
          200: "#E5C8C1",
          500: "#8C3A2E",
        },
        emerald: {
          400: "#6E9179",
          600: "#2F5C46",
        },
      },
      borderColor: {
        DEFAULT: "#E5E6E2",
      },
      boxShadow: {
        raised: "0 1px 2px rgba(25,27,26,.05), 0 8px 24px rgba(25,27,26,.07)",
        sheet: "0 -6px 40px rgba(25,27,26,.14)",
      },
    },
  },
  plugins: [],
};
