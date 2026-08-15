export default {
  content: ['./index.html', './src/**/*.{js,jsx}'],
  theme: {
    extend: {
      colors: {
        pizarra: {
          fondo: '#F5F5F2',
          linea: '#E4E4DF',
          tinta: '#2C3E50',
          medio: '#5A6C7D',
          suave: '#8B98A5',
          acento: '#4A7C7E',
          alerta: '#A23B3B',
          oro: '#B8860B',
        },
      },
      fontFamily: {
        cifra: ['ui-monospace', 'SFMono-Regular', 'Menlo', 'monospace'],
      },
    },
  },
  plugins: [],
};
