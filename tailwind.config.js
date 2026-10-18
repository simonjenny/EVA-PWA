/** @type {import('tailwindcss').Config} */
export default {
  darkMode: 'class',
  content: [
    './index.html',
    './src/**/*.{vue,js,ts,jsx,tsx}'
  ],
  theme: {
    extend: {
      colors: {
        'ios-blue': '#0A84FF',
        'ios-gray': '#F2F2F7',
        'ios-dark': '#1C1C1E',
        'ios-secondary': '#8E8E93',
        'ios-separator': '#C6C6C8',
        'ios-dark-bg': '#121214',
        'ios-dark-card': '#242426',
        'ios-dark-elevated': '#2F2F33',
        'ios-dark-separator': '#3C3C3F',
        'ios-bg': '#F2F2F7',
        'ios-label': '#1C1C1E',
        'ios-dark-secondary': '#8E8E93'
      },
      fontSize: {
        xs: ['0.85rem', '1rem'],
        sm: ['0.95rem', '1.25rem']
      },
      boxShadow: {
        card: '0 1px 3px rgba(0,0,0,0.08)'
      },
      fontFamily: {
        sans: [
          '-apple-system',
          'BlinkMacSystemFont',
          'SF Pro Display',
          'SF Pro Text',
          'Helvetica Neue',
          'Arial',
          'sans-serif'
        ]
      },
      borderRadius: {
        '2xl': '1rem',
        '3xl': '1.5rem'
      }
    }
  },
  plugins: []
}
