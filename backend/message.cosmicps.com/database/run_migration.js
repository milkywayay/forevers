const fs = require('fs');
const path = require('path');
const { pool } = require('../config/database');

async function runMigration(filename) {
  console.log(`Running migration: ${filename}`);
  
  try {
    const filePath = path.join(__dirname, 'migrations', filename);
    const sql = fs.readFileSync(filePath, 'utf8');
    
    // 分割SQL语句
    const statements = sql.split(';').filter(statement => statement.trim() !== '');
    
    for (const statement of statements) {
      await pool.execute(statement);
      console.log(`Executed: ${statement.substring(0, 50)}...`);
    }
    
    console.log(`Migration ${filename} completed successfully`);
    return true;
  } catch (error) {
    console.error(`Error running migration ${filename}:`, error);
    return false;
  }
}

async function main() {
  const migrationFile = process.argv[2];
  
  if (!migrationFile) {
    console.error('Please specify a migration file');
    process.exit(1);
  }
  
  const success = await runMigration(migrationFile);
  
  if (success) {
    console.log('Migration completed successfully');
    process.exit(0);
  } else {
    console.error('Migration failed');
    process.exit(1);
  }
}

main();