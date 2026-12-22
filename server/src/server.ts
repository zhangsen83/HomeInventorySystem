import { env } from './config.js';
import { app } from './app.js';

app.listen(env.PORT, () => console.log(`API listening on ${env.PORT}`));
