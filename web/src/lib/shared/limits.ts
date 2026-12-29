// How long names, passwords and session IDs are, as the server checks them

export const USER_NAME = { min: 3, max: 32 };
export const PASSWORD = { min: 12, max: 256 };
export const SESSION_ID = { min: 3, max: 40 };
/** An e-mail address's most characters, so also the most of what someone names their account by. */
export const EMAIL_MAX = 254;
