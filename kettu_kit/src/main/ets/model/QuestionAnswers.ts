import type { QuestionAnswer } from './DomainModels';

export function selectQuestionChoice(answer: QuestionAnswer, choice: number, multiSelect: boolean): QuestionAnswer {
  const choices = answer.choices.includes(choice) ? answer.choices.filter((value: number): boolean => value !== choice) :
    multiSelect ? answer.choices.concat([choice]) : [choice];
  return { question: answer.question, choices, text: multiSelect ? answer.text : undefined };
}

export function writeQuestionText(answer: QuestionAnswer, text: string, multiSelect: boolean): QuestionAnswer {
  return { question: answer.question, text, choices: !multiSelect && text.trim().length > 0 ? [] : answer.choices };
}
