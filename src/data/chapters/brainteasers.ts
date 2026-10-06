import {
  CalculatorIcon,
  DiceFiveIcon,
  HourglassIcon,
  LightbulbIcon,
  MapTrifoldIcon,
  PaintBrushIcon,
  PercentIcon,
} from '@phosphor-icons/react'
import { lessons, type Section } from '../lessons'

// Not a Red Book chapter, apart from the open-ended valuation questions (p. 51). The point is the
// reasoning out loud, not the final number.
export const BRAINTEASERS: Section[] = [
  {
    id: 'bt-estimation',
    title: 'Estimation & Market Sizing',
    color: '#c46adf',
    lessons: lessons('bt-e', [
      [
        'Market Sizing',
        "We'll break a question like how many gas stations are in the US into assumptions you can defend.",
        MapTrifoldIcon,
      ],
      [
        'Valuing the Unusual',
        "We'll work through open-ended questions like how you'd value a painting, a sports team, or a pizza shop.",
        PaintBrushIcon,
      ],
    ]),
  },
  {
    id: 'bt-logic',
    title: 'Logic & Probability',
    color: '#c46adf',
    lessons: lessons('bt-l', [
      [
        'Probability & Expected Value',
        "We'll reason through dice, cards, and coin-flip games, and when a bet is worth taking.",
        DiceFiveIcon,
      ],
      [
        'Classic Logic Puzzles',
        "We'll tackle puzzles like the two ropes that burn unevenly, and how to think out loud when you're stuck.",
        HourglassIcon,
      ],
      [
        'Thinking Out Loud',
        "We'll practice structuring an answer you don't know yet, so the interviewer can follow your reasoning.",
        LightbulbIcon,
      ],
    ]),
  },
  {
    id: 'bt-math',
    title: 'Mental Math',
    color: '#c46adf',
    lessons: lessons('bt-m', [
      [
        'Percentages & Quick Multiplication',
        "We'll build shortcuts for percentages, growth rates, and multiplying large numbers without a calculator.",
        PercentIcon,
      ],
      [
        'Compounding & the Rule of 72',
        "We'll estimate doubling times, returns, and multiples in your head, and check the answer makes sense.",
        CalculatorIcon,
      ],
    ]),
  },
]
