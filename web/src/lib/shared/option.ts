// Choices in a list
import { type Decoder, nullable, object, string } from './json.ts';

/** A choice in a list: what it stands for, and its words. */
export interface Option {
  value: string;
  label: string;
}

/** An account to choose: its ID and its name (`invited`: none yet, its address). */
export interface UserRef {
  id: string;
  label: string;
  invited: boolean;
}

const user = object({ id: string, name: nullable(string), email: nullable(string) });

export const userRef: Decoder<UserRef> = (value) => {
  const { id, name, email } = user(value);
  return { id, label: name ?? email ?? id, invited: name === null };
};
